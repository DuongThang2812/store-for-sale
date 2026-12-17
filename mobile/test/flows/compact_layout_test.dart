import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app/theme.dart';

import 'business_screens_test.dart' as fixtures;

import 'package:mobile/features/debt/presentation/debt_controller.dart';
import 'package:mobile/features/debt/presentation/debt_screen.dart';
import 'package:mobile/features/history/presentation/history_controller.dart';
import 'package:mobile/features/history/presentation/history_screen.dart';
import 'package:mobile/features/inventory/presentation/inventory_controller.dart';
import 'package:mobile/features/inventory/presentation/inventory_screen.dart';
import 'package:mobile/features/inventory/presentation/restock_controller.dart';
import 'package:mobile/features/inventory/presentation/restock_screen.dart';
import 'package:mobile/features/reports/presentation/report_controller.dart';
import 'package:mobile/features/reports/presentation/report_screen.dart';
import 'package:mobile/features/sales/data/mock_sales_repository.dart';
import 'package:mobile/features/sales/presentation/pos_controller.dart';
import 'package:mobile/features/sales/presentation/pos_screen.dart';

void main() {
  testWidgets('320dp dark 200% bán hàng và mở giỏ', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final salesRepository = fixtures.RecordingSalesRepository();
    final controller = PosController(
      salesRepository: salesRepository,
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: PosScreen(posController: controller, canManageDebt: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
    final add = find.byIcon(Icons.add_shopping_cart_rounded).first;
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final unit = find.text('Chọn').first;
    await tester.ensureVisible(unit);
    await tester.tap(unit);
    await tester.pumpAndSettle();
    expect(controller.cartCount, 1);
    await tester.tap(find.text('Xem giỏ & Thu tiền'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Giỏ hàng ('), findsOneWidget);
  });
  testWidgets('320dp dark 200% kho chủ tiệm', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final inventoryRepository = fixtures.RecordingInventoryRepository();
    final controller = InventoryController(
      inventoryRepository: inventoryRepository,
      salesRepository: MockSalesRepository(),
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: InventoryScreen(inventoryController: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('320dp dark 200% kho nhân viên', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = InventoryController(
      inventoryRepository: fixtures.RecordingInventoryRepository(),
      salesRepository: MockSalesRepository(),
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: InventoryScreen(inventoryController: controller, canCount: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('320dp dark 200% sổ nợ', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = fixtures.RecordingSalesRepository();
    final controller = DebtController(
      salesRepository: repository,
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: DebtScreen(debtController: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('320dp dark 200% nhập hàng', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final inventoryRepository = fixtures.RecordingInventoryRepository();
    final controller = RestockController(
      inventoryRepository: inventoryRepository,
      salesRepository: MockSalesRepository(),
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: RestockScreen(restockController: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('320dp dark 200% báo cáo', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = fixtures.RecordingReportRepository();
    final controller = ReportController(
      reportRepository: repository,
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: ReportScreen(reportController: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
  testWidgets('320dp dark 200% lịch sử', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = HistoryController(
      salesRepository: MockSalesRepository(),
      storeId: 'test-store',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: HistoryScreen(historyController: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
  });
}
