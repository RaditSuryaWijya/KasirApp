# KasirRetail POS (Flutter — Offline-First)

Aplikasi kasir (POS) mobile **offline-first** berbasis **Flutter + SQLite** yang dirancang khusus untuk operasional **Bisnis Retail** (produk ber-barcode, non-barcode, maupun multi-varian Ukuran × Warna) dengan **biaya server Rp0** menggunakan **Google Drive `appDataFolder`**.

## Fitur Utama
- **100% Offline-First (SQLite):** Transaksi, pencarian cepat, manajemen stok, shift, dan cetak struk tetap berjalan tanpa internet.
- **Katalog & Varian Matriks:** Generator varian otomatis (`Ukuran × Warna`), Auto-SKU, tab Favorit untuk item non-barcode, dan **Cetak Label Barcode Code-128** (Stiker Thermal `33×15mm` & Grid A4 PDF).
- **Scanner Barcode Native + HID:** Kamera native `mobile_scanner` (Mode Pop-up & Continuous Dock 35%, debounce 1,5 dtk, haptic, torch) serta dukungan **Barcode Scanner eksternal (Bluetooth/USB HID)**.
- **Kasir Adaptif (HP & Tablet):** Split-screen pada tablet, bottom sheet pada HP, Hold/Parkir Keranjang, Diskon, Quick Cash, dan **Split Payment**.
- **Struk Thermal & Digital:** Cetak langsung ke printer thermal **Bluetooth ESC/POS (58mm/80mm)** + **Kirim Struk WhatsApp 1-Tap**.
- **Inventori & Kartu Stok:** Pemotongan stok atomik, peringatan stok menipis, Restock, Stock Opname, dan Void/Retur dengan pengembalian stok.
- **Shift, Laporan & Backup Cloud:** Buka/tutup shift kasir (rekonsiliasi selisih kas), laporan omzet/HPP/laba kotor + Export CSV, serta backup terkompresi GZIP ke **Google Drive `appDataFolder`** + backup JSON lokal.

## Menjalankan Proyek
1. Pastikan **Flutter SDK (>= 3.4)** sudah terpasang (`flutter doctor`).
2. Jika baru pertama kali clone tanpa folder platform lengkap, jalankan sekali untuk melengkapi file runner Android/iOS:
   ```bash
   flutter create --org com.kasirlokal --project-name kasir_retail_flutter .
   ```
   *(Jangan timpa `lib/`, `pubspec.yaml`, dan `android/app/src/main/AndroidManifest.xml`.)*
3. Install dependensi, jalankan test, dan jalankan di perangkat:
   ```bash
   flutter pub get
   flutter test
   flutter run
   ```
4. Build APK release Android:
   ```bash
   flutter build apk --release
   ```

## Setup Google Drive Backup (`appDataFolder`)
1. Aktifkan **Google Drive API** di Google Cloud Console.
2. Buat OAuth Client ID tipe **Android** dengan package name `com.kasirlokal.retail` dan SHA-1 keystore Anda (`keytool -list -v ...`).
3. Tambahkan scope `https://www.googleapis.com/auth/drive.appdata` di OAuth Consent Screen.
