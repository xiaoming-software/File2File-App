import 'package:url_launcher/url_launcher.dart';

/// 产品生态外链（官网 / GitHub），安卓与 iOS 均用系统浏览器打开。
class EcosystemLinks {
  EcosystemLinks._();

  static final webrpcHome = Uri.parse('https://www.webrpc.cn/');
  static final webrpcOrders = Uri.parse('https://www.webrpc.cn/#orders');
  static final appRepo =
      Uri.parse('https://github.com/xiaoming-software/File2File-App');
  static final appReleases =
      Uri.parse('https://github.com/xiaoming-software/File2File-App/releases');
  static final desktopRepo =
      Uri.parse('https://github.com/xiaoming-software/File2File-Desktop');
  static final mywebdiskRepo =
      Uri.parse('https://github.com/xiaoming-software/mywebdisk');

  static Future<bool> open(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
}
