import 'package:url_launcher/url_launcher.dart';

abstract final class TobyLegalUrls {
  static final privacy = Uri.parse(
    'https://toby-tv.onrender.com/api/v1/legal/privacy',
  );
  static final terms = Uri.parse(
    'https://toby-tv.onrender.com/api/v1/legal/terms',
  );
  static final accountDeletion = Uri.parse(
    'https://toby-tv.onrender.com/api/v1/legal/account-deletion',
  );
}

Future<bool> openTobyLegalUrl(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);
