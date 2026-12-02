// BlablaX — call signalling interface.
//
// UI + signalling interface ONLY — not a working call without a TURN/STUN
// server, signalling backend and flutter_webrtc wiring.

/// Minimal signalling contract for a call.
///
/// TODO: implement with the real signalling backend (join/leave/mute
/// signalling, ICE, TURN/STUN) and flutter_webrtc wiring. Do not claim
/// WebRTC works until that implementation lands.
abstract class CallSignalling {
  /// Join the call for [conversationId]. [isVideo] selects audio/video.
  Future<void> joinCall({
    required String conversationId,
    required bool isVideo,
  });

  /// Leave the current call.
  Future<void> leaveCall();

  /// Mute/unmute the local microphone.
  Future<void> toggleMute({required bool muted});
}
