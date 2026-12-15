import 'dart:typed_data';
import 'package:barcode/barcode.dart' as bc;
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:printing/printing.dart';
import '../engine/pos_calculator.dart';
import '../models/models.dart';

class PrinterService {
  static Future<List<BluetoothInfo>> getPairedPrinters() async {
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) {
      throw Exception('Bluetooth belum aktif. Nyalakan Bluetooth terlebih dahulu.');
    }
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<bool> connect(String macAddress) async {
    return PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
  }

  static Future<void> printThermalReceipt(
    TransactionRecord tx,
    StoreSettings settings,
  ) async {
    if (settings.printerMac == null || settings.printerMac!.isEmpty) {
      throw Exception('Printer Bluetooth belum dipilih di Pengaturan.');
    }

    var connected = await PrintBluetoothThermal.connectionStatus;
    if (!connected) {
      connected = await PrintBluetoothThermal.connect(
        macPrinterAddress: settings.printerMac!,
      );
    }
    if (!connected) {
      throw Exception('Gagal terhubung ke printer ${settings.printerName ?? settings.printerMac}.');
    }

    final profile = await CapabilityProfile.load();
    final paper = settings.receiptWidth == '80mm' ? PaperSize.mm80 : PaperSize.mm58;
    final gen = Generator(paper, profile);
    final bytes = <int>[];
    final sym = settings.currencySymbol;

    bytes.addAll(gen.reset());
    bytes.addAll(gen.text(
      settings.storeName,
      styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2),
    ));
    if (settings.storeAddress.isNotEmpty) {
      bytes.addAll(gen.text(settings.storeAddress, styles: const PosStyles(align: PosAlign.center)));
    }
    if (settings.storePhone.isNotEmpty) {
      bytes.addAll(gen.text('Telp: ${settings.storePhone}', styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(gen.hr());

    final dt = DateTime.fromMillisecondsSinceEpoch(tx.createdAt);
    final dtStr =
        '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    bytes.addAll(gen.text('No : ${tx.invoiceNo}'));
    bytes.addAll(gen.text('Tgl: $dtStr'));
    if (tx.customerName != null && tx.customerName!.isNotEmpty) {
      bytes.addAll(gen.text('Plg: ${tx.customerName}'));
    }
    bytes.addAll(gen.hr());

    for (final item in tx.items) {
      final label = item.variantName != null && item.variantName!.isNotEmpty
          ? '${item.name} (${item.variantName})'
          : item.name;
      bytes.addAll(gen.text(label, styles: const PosStyles(bold: true)));
      bytes.addAll(gen.row([
        PosColumn(
          text: '${item.qty} x ${formatRupiah(item.unitPrice, symbol: sym)}',
          width: 7,
        ),
        PosColumn(
          text: formatRupiah(item.lineTotal, symbol: sym),
          width: 5,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]));
    }

    bytes.addAll(gen.hr());
    bytes.addAll(gen.row([
      PosColumn(text: 'Subtotal', width: 6),
      PosColumn(
        text: formatRupiah(tx.subtotal, symbol: sym),
        width: 6,
        styles: const PosStyles(align: PosAlign.right),
      ),
    ]));
    if (tx.discountAmount > 0) {
      bytes.addAll(gen.row([
        PosColumn(text: 'Diskon', width: 6),
        PosColumn(
          text: '-${formatRupiah(tx.discountAmount, symbol: sym)}',
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]));
    }
    if (tx.taxAmount > 0) {
      bytes.addAll(gen.row([
        PosColumn(text: '${tx.taxName} (${tx.taxRate.toStringAsFixed(0)}%)', width: 6),
        PosColumn(
          text: formatRupiah(tx.taxAmount, symbol: sym),
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]));
    }
    bytes.addAll(gen.row([
      PosColumn(text: 'TOTAL', width: 5, styles: const PosStyles(bold: true)),
      PosColumn(
        text: formatRupiah(tx.total, symbol: sym),
        width: 7,
        styles: const PosStyles(align: PosAlign.right, bold: true),
      ),
    ]));
    bytes.addAll(gen.hr());

    for (final p in tx.payments) {
      bytes.addAll(gen.row([
        PosColumn(text: p.methodName, width: 6),
        PosColumn(
          text: formatRupiah(p.amount, symbol: sym),
          width: 6,
          styles: const PosStyles(align: PosAlign.right),
        ),
      ]));
    }
    bytes.addAll(gen.row([
      PosColumn(text: 'Kembalian', width: 6, styles: const PosStyles(bold: true)),
      PosColumn(
        text: formatRupiah(tx.changeAmount, symbol: sym),
        width: 6,
        styles: const PosStyles(align: PosAlign.right, bold: true),
      ),
    ]));

    if (settings.receiptFooter.isNotEmpty) {
      bytes.addAll(gen.feed(1));
      bytes.addAll(gen.text(settings.receiptFooter, styles: const PosStyles(align: PosAlign.center)));
    }
    bytes.addAll(gen.feed(3));
    bytes.addAll(gen.cut());

    final ok = await PrintBluetoothThermal.writeBytes(bytes);
    if (!ok) throw Exception('Gagal mengirim data cetak ke printer.');
  }

  /// Generates printable Code-128 Barcode Sticker PDF (Thermal 33x15mm or A4 Grid).
  static Future<Uint8List> buildBarcodeLabelPdf({
    required String productName,
    String? variantName,
    required String code,
    required int price,
    required String currencySymbol,
    required bool thermal33x15,
    required int copies,
  }) async {
    final doc = pw.Document();
    final safeCopies = copies.clamp(1, 60);

    pw.Widget buildTile({required double width, required double height}) {
      return pw.Container(
        width: width,
        height: height,
        padding: const pw.EdgeInsets.all(2),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 0.4),
        ),
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            pw.Text(
              productName,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(fontSize: thermal33x15 ? 5.5 : 8, fontWeight: pw.FontWeight.bold),
            ),
            if (variantName != null && variantName.isNotEmpty)
              pw.Text(
                variantName,
                maxLines: 1,
                style: pw.TextStyle(fontSize: thermal33x15 ? 4.8 : 7, color: PdfColors.grey700),
              ),
            pw.Text(
              formatRupiah(price, symbol: currencySymbol),
              style: pw.TextStyle(fontSize: thermal33x15 ? 6 : 9, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 1.5),
            pw.BarcodeWidget(
              barcode: bc.Barcode.code128(),
              data: code,
              width: width - 6,
              height: thermal33x15 ? 16 : 30,
              drawText: true,
              textStyle: pw.TextStyle(fontSize: thermal33x15 ? 4.5 : 7),
            ),
          ],
        ),
      );
    }

    if (thermal33x15) {
      final pageFormat = PdfPageFormat(
        33 * PdfPageFormat.mm,
        15 * PdfPageFormat.mm,
        marginAll: 0.5 * PdfPageFormat.mm,
      );
      for (var i = 0; i < safeCopies; i++) {
        doc.addPage(
          pw.Page(
            pageFormat: pageFormat,
            build: (_) => pw.Center(
              child: buildTile(
                width: 32 * PdfPageFormat.mm,
                height: 14 * PdfPageFormat.mm,
              ),
            ),
          ),
        );
      }
    } else {
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
          build: (_) => [
            pw.Wrap(
              spacing: 4 * PdfPageFormat.mm,
              runSpacing: 4 * PdfPageFormat.mm,
              children: List.generate(
                safeCopies,
                (_) => buildTile(
                  width: 44 * PdfPageFormat.mm,
                  height: 26 * PdfPageFormat.mm,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return doc.save();
  }

  static Future<void> previewAndPrintLabels({
    required String productName,
    String? variantName,
    required String code,
    required int price,
    required String currencySymbol,
    required bool thermal33x15,
    required int copies,
  }) async {
    await Printing.layoutPdf(
      name: 'label-$code.pdf',
      onLayout: (_) => buildBarcodeLabelPdf(
        productName: productName,
        variantName: variantName,
        code: code,
        price: price,
        currencySymbol: currencySymbol,
        thermal33x15: thermal33x15,
        copies: copies,
      ),
    );
  }
}
