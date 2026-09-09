import 'movie_share_ports.dart';
import 'share_card_file_store_stub.dart'
    if (dart.library.io) 'share_card_file_store_io.dart'
    as platform;

ShareCardFileStore createShareCardFileStore() =>
    platform.createShareCardFileStore();
