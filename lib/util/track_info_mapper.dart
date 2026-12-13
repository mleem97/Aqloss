import 'package:aqloss/models/track.dart';
import 'package:aqloss/src/rust/lib.dart' show TrackInfo;

Track trackFromInfo(TrackInfo info) => Track(
  path: info.path,
  title: info.title,
  artist: info.artist,
  album: info.album,
  albumArtist: info.albumArtist,
  trackNumber: info.trackNumber?.toInt(),
  durationSecs: info.durationSecs,
  sampleRate: info.sampleRate,
  bitDepth: info.bitDepth?.toInt(),
  channels: info.channels,
  format: info.format,
  fileSizeBytes: info.fileSizeBytes.toInt(),
  replayGainTrack: info.replayGainTrack,
  replayGainAlbum: info.replayGainAlbum,
);
