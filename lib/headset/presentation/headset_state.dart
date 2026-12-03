import '../data/headset_snapshot.dart';

class HeadsetState {
  const HeadsetState.fromSnapshot(this.snapshot, {this.showRawFrames = false});

  final HeadsetSnapshot snapshot;
  final bool showRawFrames;
}
