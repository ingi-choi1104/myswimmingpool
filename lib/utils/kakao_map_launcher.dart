import 'package:url_launcher/url_launcher.dart';
import '../models/swimming_pool.dart';

class KakaoMapLauncher {
  static Future<void> open(SwimmingPool pool) async {
    if (pool.hasCoordinates) {
      await _openWithCoords(pool);
    } else {
      await _openWithSearch(pool.address);
    }
  }

  static Future<void> _openWithCoords(SwimmingPool pool) async {
    final lat = pool.latitude!;
    final lon = pool.longitude!;
    final name = Uri.encodeComponent(pool.name);

    // 카카오맵 앱 딥링크
    final appUri = Uri.parse('kakaomap://look?p=$lat,$lon');
    // 웹 폴백
    final webUri =
        Uri.parse('https://map.kakao.com/link/map/$name,$lat,$lon');

    if (!await launchUrl(appUri)) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> _openWithSearch(String address) async {
    final q = Uri.encodeComponent(address);
    final appUri = Uri.parse('kakaomap://search?q=$q');
    final webUri =
        Uri.parse('https://map.kakao.com/link/search/$q');

    if (!await launchUrl(appUri)) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }
}
