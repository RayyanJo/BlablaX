// BlablaX — call screen.
//
// UI + signalling interface ONLY — not a working call without a TURN/STUN
// server, signalling backend and flutter_webrtc wiring.
//
// Do NOT claim WebRTC works. All toggles below are local UI state only;
// the timer is a local stopwatch for display; no media is actually
// connected until CallSignalling + flutter_webrtc are implemented.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.conversationId,
    required this.isVideo,
  });

  final String conversationId;
  final bool isVideo;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

enum _CallState { connecting, ringing, inCall }

class _CallScreenState extends State<CallScreen> {
  // TODO(calls): replace with real call state from CallSignalling /
  // flutter_webrtc once the signalling backend + TURN/STUN land.
  _CallState _callState = _CallState.connecting;
  bool _isMuted = false;
  bool _isSpeakerOn = false;
  bool _isCameraOff = false;
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    // Local display timer only — not a real call duration.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed += const Duration(seconds: 1));
    });
    // TODO(calls): drive _callState from real signalling events.
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _stateLabel => switch (_callState) {
        _CallState.connecting => 'Connecting…',
        _CallState.ringing => 'Ringing…',
        _CallState.inCall => 'In call',
      };

  String _formatElapsed(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isVideo ? 'Video call' : 'Voice call'),
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xFF1B1440),
              Color(0xFF0E0B1E),
              Color(0xFF0A2E2A),
            ],
          ),
        ),
        child: SafeArea(
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white),
            child: Column(
              children: [
                const SizedBox(height: BlablaXSpace.xxl),
                // TODO(calls): avatar + name should come from the
                // conversation (chat feature, owned by another agent).
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: BlablaXColors.ringGradient,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Color(0x6622C55E),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: const CircleAvatar(
                    radius: 52,
                    backgroundColor: Color(0xFF241E44),
                    child: Icon(
                      Icons.person,
                      size: 52,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: BlablaXSpace.lg),
                const Text(
                  'Contact name',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: BlablaXSpace.xs),
                Text(
                  _stateLabel,
                  style: const TextStyle(color: BlablaXColors.teal),
                ),
                Text(
                  _formatElapsed(_elapsed),
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: BlablaXSpace.xxl),
                if (widget.isVideo)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(
                          BlablaXRadius.card,
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                        ),
                      ),
                      alignment: Alignment.center,
                      // TODO: RTCVideoView — local video preview placeholder only.
                      child: const Text(
                        'Local video preview — TODO: RTCVideoView',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                const SizedBox(height: BlablaXSpace.xxl),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallButton(
                      icon: _isMuted ? Icons.mic_off : Icons.mic,
                      label: 'Mute',
                      isActive: _isMuted,
                      onPressed: () {
                        // Local UI state only.
                        // TODO(calls): wire to CallSignalling.toggleMute.
                        setState(() => _isMuted = !_isMuted);
                      },
                    ),
                    _CallButton(
                      icon: Icons.volume_up,
                      label: 'Speaker',
                      isActive: _isSpeakerOn,
                      onPressed: () =>
                          setState(() => _isSpeakerOn = !_isSpeakerOn),
                    ),
                    if (widget.isVideo)
                      _CallButton(
                        icon:
                            _isCameraOff ? Icons.videocam_off : Icons.videocam,
                        label: 'Camera',
                        isActive: _isCameraOff,
                        onPressed: () =>
                            setState(() => _isCameraOff = !_isCameraOff),
                      ),
                  ],
                ),
                const SizedBox(height: BlablaXSpace.xxl),
                GradientActionButton(
                  icon: Icons.call_end,
                  tooltip: 'End call',
                  size: 72,
                  gradient: BlablaXColors.dangerGradient,
                  onPressed: () {
                    // TODO(calls): call CallSignalling.leaveCall() once implemented.
                    Navigator.of(context).pop();
                  },
                ),
                const SizedBox(height: BlablaXSpace.xxl),
                // Dev affordance to preview the in-call state label.
                // TODO(calls): remove once real signalling drives _callState.
                TextButton(
                  onPressed: () {
                    setState(() {
                      _callState = _CallState.values[
                          (_callState.index + 1) % _CallState.values.length];
                    });
                  },
                  child: const Text(
                    'Preview next call state (dev only)',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive
                ? BlablaXColors.violet
                : Colors.white.withOpacity(0.12),
            border: Border.all(color: Colors.white.withOpacity(0.2)),
            boxShadow: isActive
                ? BlablaXShadows.floating(isDark: true)
                : null,
          ),
          child: IconButton(
            icon: Icon(icon, color: Colors.white),
            onPressed: onPressed,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}
