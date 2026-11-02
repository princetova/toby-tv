import 'profile_artwork_file_store_contract.dart';
import 'profile_artwork_file_store_stub.dart'
    if (dart.library.io) 'profile_artwork_file_store_io.dart'
    as platform;

export 'profile_artwork_file_store_contract.dart';

ProfileArtworkFileStore createProfileArtworkFileStore() =>
    platform.createProfileArtworkFileStore();
