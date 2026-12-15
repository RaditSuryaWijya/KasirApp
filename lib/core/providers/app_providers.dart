import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../db/app_database.dart';
import '../engine/pos_calculator.dart';
import '../models/models.dart';

// Incrementing this counter triggers all DB-backed providers to reload instantly.
final dbTickProvider = StateProvider<int>((ref) => 0);

void invalidateDb(WidgetRef ref) {
  ref.read(dbTickProvider.notifier).state++;
}

final settingsProvider = FutureProvider<StoreSettings>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getSettings();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getCategories();
});

final productsProvider = FutureProvider<List<Product>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getProducts();
});

final variantsProvider = FutureProvider<List<ProductVariant>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getAllVariants();
});

final heldCartsProvider = FutureProvider<List<HeldCart>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getHeldCarts();
});

final transactionsProvider = FutureProvider<List<TransactionRecord>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getTransactions();
});

final stockMovementsProvider = FutureProvider<List<StockMovement>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getStockMovements();
});

final shiftsProvider = FutureProvider<List<ShiftRecord>>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getShifts();
});

final openShiftProvider = FutureProvider<ShiftRecord?>((ref) async {
  ref.watch(dbTickProvider);
  return AppDatabase.instance.getOpenShift();
});

class CartState {
  final List<CartItem> items;
  final String? heldCartId;
  final String customerName;
  final String customerPhone;
  final String discountType; // 'fixed' | 'percent'
  final int discountValue;

  const CartState({
    this.items = const [],
    this.heldCartId,
    this.customerName = '',
    this.customerPhone = '',
    this.discountType = 'fixed',
    this.discountValue = 0,
  });

  int get totalQty => items.fold<int>(0, (s, i) => s + i.qty);

  CartState copyWith({
    List<CartItem>? items,
    String? heldCartId,
    bool clearHeldId = false,
    String? customerName,
    String? customerPhone,
    String? discountType,
    int? discountValue,
  }) =>
      CartState(
        items: items ?? this.items,
        heldCartId: clearHeldId ? null : (heldCartId ?? this.heldCartId),
        customerName: customerName ?? this.customerName,
        customerPhone: customerPhone ?? this.customerPhone,
        discountType: discountType ?? this.discountType,
        discountValue: discountValue ?? this.discountValue,
      );
}

class CartNotifier extends StateNotifier<CartState> {
  CartNotifier() : super(const CartState());

  void addItem(CartItem item) {
    final idx = state.items.indexWhere(
      (i) =>
          !item.isCustom &&
          i.productId == item.productId &&
          i.variantId == item.variantId,
    );
    if (idx >= 0) {
      final updated = [...state.items];
      updated[idx] = updated[idx].copyWith(qty: updated[idx].qty + item.qty);
      state = state.copyWith(items: updated);
    } else {
      state = state.copyWith(items: [...state.items, item]);
    }
  }

  void increment(String lineId) {
    state = state.copyWith(
      items: state.items
          .map((i) => i.lineId == lineId ? i.copyWith(qty: i.qty + 1) : i)
          .toList(),
    );
  }

  void decrement(String lineId) {
    state = state.copyWith(
      items: state.items
          .map((i) => i.lineId == lineId ? i.copyWith(qty: i.qty - 1) : i)
          .where((i) => i.qty > 0)
          .toList(),
    );
  }

  void setCustomer({String? name, String? phone}) {
    state = state.copyWith(customerName: name, customerPhone: phone);
  }

  void setDiscount({String? type, int? value}) {
    state = state.copyWith(discountType: type, discountValue: value);
  }

  void loadHeldCart(HeldCart held) {
    state = CartState(
      items: held.items,
      heldCartId: held.id,
      customerName: held.customerName ?? '',
      discountType: held.discountType,
      discountValue: held.discountValue,
    );
  }

  void clear() {
    state = const CartState();
  }

  PosTotals computeTotals(StoreSettings settings) => calculateTotals(
        items: state.items,
        discountType: state.discountType,
        discountValue: state.discountValue,
        taxRate: settings.taxRate,
        taxMode: settings.taxMode,
      );
}

final cartProvider = StateNotifierProvider<CartNotifier, CartState>(
  (ref) => CartNotifier(),
);
