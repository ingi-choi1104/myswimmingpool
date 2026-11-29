import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'services/data_loader.dart';
import 'services/favorites_service.dart';
import 'services/operation_catalog.dart';
import 'services/usage_metrics.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await MobileAds.instance.initialize();
  await DataLoader.loadInitialDataIfNeeded();
  // 번들 데이터 로드 후, Firebase에 더 최신 버전이 있으면 내려받아 교체
  await DataLoader.syncFromFirebaseIfNeeded();
  // 즐겨찾기 로컬 캐시 로드 + pool_id 도입 전 옛 키('이름|주소') 1회 이전
  await FavoritesService.load();
  await FavoritesService.migrateLegacyKeysIfNeeded();
  await OperationCatalog.instance.loadLocal();
  await UsageMetrics.instance.initialize();
  runApp(const MySwimmingPoolApp());
  OperationCatalog.instance.startRemote();
}

class MySwimmingPoolApp extends StatelessWidget {
  const MySwimmingPoolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '우리동네 수영장',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: const HomeScreen(),
    );
  }

  ThemeData _buildTheme() {
    const primary = Color(0xFF1565C0);
    final cs = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      primary: primary,
      secondary: const Color(0xFF0097A7),
      surface: const Color(0xFFF8FAFF),
      onSurface: const Color(0xFF1A1A2E),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: const Color(0xFFF0F4FF),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        shadowColor: Colors.black12,
        titleTextStyle: const TextStyle(
          color: Color(0xFF1A1A2E),
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: cs.primary),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        color: Colors.white,
        margin: EdgeInsets.zero,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: Color(0xFF1A1A2E),
        ),
        titleLarge: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: Color(0xFF1A1A2E),
        ),
        titleMedium: TextStyle(
          fontWeight: FontWeight.w600,
          color: Color(0xFF1A1A2E),
        ),
        bodyMedium: TextStyle(color: Color(0xFF4A4A6A)),
        bodySmall: TextStyle(color: Color(0xFF8888AA)),
      ),
    );
  }
}
