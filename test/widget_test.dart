import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moto_car_log/app.dart';
import 'package:moto_car_log/core/i18n/app_strings.dart';
import 'package:moto_car_log/core/storage/local_store.dart';
import 'package:moto_car_log/features/car/domain/templates.dart';

/// End-to-end widget flow: empty start (no seeded personal vehicle) →
/// onboarding → add vehicle via brand/model picker → home → language
/// switch → pushed fuel form + paywall sheet fully in English, no raw
/// catalogue keys anywhere (the Pantry dialog bug regression).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppStrings strings;
  late TemplateLibrary library;
  late CountryPacks packs;

  setUpAll(() async {
    strings = await AppStrings.load();
    library = await TemplateLibrary.load();
    packs = await CountryPacks.load();
  });

  testWidgets('empty start, add CX-5, bilingual pushed routes and sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotoCarLogApp(
        localStore: InMemoryLocalStore(),
        appStrings: strings,
        library: library,
        countryPacks: packs,
      ),
    );
    await tester.pumpAndSettle();

    // Onboarding in Vietnamese, no vehicle seeded.
    expect(find.text('Xe của bạn, không quên mốc nào'), findsOneWidget);
    await tester.tap(find.text('Tiếp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bắt đầu'));
    await tester.pumpAndSettle();

    // Empty home guides the user to add their own first vehicle.
    expect(find.textContaining('Chưa có xe nào'), findsOneWidget);
    await tester.tap(find.text('Thêm xe'));
    await tester.pumpAndSettle();

    // Brand → model → schedule preview → form.
    expect(find.text('Chọn hãng xe'), findsOneWidget);
    await tester.tap(find.text('Mazda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CX-5'));
    await tester.pumpAndSettle();
    expect(find.text('Bộ mốc bảo dưỡng sẽ nạp'), findsOneWidget);
    expect(find.textContaining('Thay dầu động cơ'), findsWidgets);
    await tester.ensureVisible(find.text('Tiếp').last);
    await tester.tap(find.text('Tiếp').last);
    await tester.pumpAndSettle();
    expect(find.text('Thêm xe'), findsWidgets);
    await tester.ensureVisible(find.text('Lưu').last);
    await tester.tap(find.text('Lưu').last);
    await tester.pumpAndSettle();

    // Home now shows the vehicle the user just created.
    expect(find.text('CX-5'), findsWidgets);
    expect(find.text('Việc sắp tới'), findsOneWidget);

    // Switch to English: whole shell flips.
    await tester.tap(find.byIcon(Icons.language_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Việc sắp tới'), findsNothing);

    // Pushed route (fuel form) is fully English — scope above Navigator.
    await tester.tap(find.text('Log fuel'));
    await tester.pumpAndSettle();
    expect(find.text('Odometer (km)'), findsOneWidget);
    expect(find.text('Litres'), findsOneWidget);
    expect(find.text('field_fuel_odometer'), findsNothing);
    expect(find.text('Số km hiện tại'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Reminders tab in English with template task names localized.
    await tester.tap(find.text('Reminders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Engine oil'), findsWidgets);
    expect(find.textContaining('Thay dầu'), findsNothing);

    // Settings → paywall sheet in English.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pro plan'));
    await tester.tap(find.text('Pro plan'));
    await tester.pumpAndSettle();
    expect(find.text('Go Pro'), findsOneWidget);
    expect(find.textContaining('still to be decided'), findsOneWidget);
    expect(find.text('paywall_body'), findsNothing);
  });
}
