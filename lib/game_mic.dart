import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'call_service.dart';
import 'ken_log.dart';

/// Mikwo an tan reyèl nan tout jwèt yo (Kendy 2026-12-24):
/// pandan w ap jwe, ou peze mikwo a pou w pale ak advèsè a an
/// dirèk, ou peze l ankò pou w fèmen l. Signe a chanje: mikwo
/// louvri (vèt, ap pale) / mikwo fèmen (wouj bare). LiveKit
/// odyo sèlman, room `game-<session_id>`, token via Edge
/// `livekit-token` branch game_session_id (sèvè a verifye ou
/// se patisipan sesyon an). Fèmen mikwo a = mute, ou rete
/// konekte pou w tande advèsè a epi re-louvri touswit. Lè w
/// kite paj jwèt la, koneksyon an fèmen nèt.
enum GameMicState { off, connecting, open, muted }

class GameVoiceService {
  GameVoiceService._();
  static final GameMicService instance = GameVoiceService._();

  final ValueNotifier<GameMicState> state =
      ValueNotifier<GameMicState>(GameMicState.off);
  final ValueNotifier<bool> otherSpeaking = ValueNotifier<bool>(false);
  final ValueNotifier<bool> otherPresent = ValueNotifier<bool>(false);
  final ValueNotifier<bool> opponentMuted = ValueNotifier<bool>(false);
  final ValueNotifier<bool> iAmSpeaking = ValueNotifier<bool>(false);

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  String? _sessionId;
  bool _busy = false;

  String? get sessionId => _sessionId;
  bool get isConnected =>
      state.value == GameMicState.open || state.value == GameMicState.muted;

  SupabaseClient get _client => Supabase.instance.client;

  /// Peze bouton an: premye fwa konekte + mikwo louvri, apre sa
  /// chak peze louvri/fèmen mikwo a. Retounen mesaj erè oswa null.
  Future<String?> toggle(String sessionId) async {
    if (_busy) return null;
    if (_sessionId != null && _sessionId != sessionId) {
      await disconnect();
    }
    if (!isConnected) {
      return _connect(sessionId, startMuted: false);
    }
    return _setMuted(state.value == GameMicState.open);
  }

  /// Antre nan sesyon jwèt la: konekte an silans, mikwo FÈMEN
  /// pa defò (Kendy: mikwo fèmen defo). Ou tande advèsè a si li
  /// louvri pa l la; ou peze bouton an pou w pale.
  Future<void> autoJoin(String sessionId) async {
    if (_busy || isConnected && _sessionId == sessionId) return;
    if (CallService.instance.state.value.isActive) return;
    if (_sessionId != null && _sessionId != sessionId) {
      await disconnect();
    }
    await _connect(sessionId, startMuted: true);
  }

  /// Muet advèsè a bò pa w sèlman: ou pa tande l, li pa konnen,
  /// mikwo pa l la rete jan l ye a.
  Future<void> toggleOpponentMute() async {
    final room = _room;
    if (room == null || !isConnected) return;
    final next = !opponentMuted.value;
    opponentMuted.value = next;
    for (final participant in room.remoteParticipants.values) {
      for (final pub in participant.audioTrackPublications) {
        try {
          if (next) {
            await pub.disable();
          } else {
            await pub.enable();
          }
        } catch (_) {}
      }
    }
    if (next) otherSpeaking.value = false;
  }

  Future<String?> _connect(String sessionId, {required bool startMuted}) async {
    _busy = true;
    _sessionId = sessionId;
    state.value = GameMicState.connecting;
    lk.Room? room;
    lk.EventsListener<lk.RoomEvent>? listener;
    try {
      if (!startMuted) {
        final permission = await Permission.microphone.request();
        if (!permission.isGranted) {
          state.value = GameMicState.off;
          return AppSettings.instance.t('gameMicPermission');
        }
      }
      final res = await _client.functions.invoke('livekit-token', body: {
        'game_match_id': sessionId
      }).timeout(const Duration(seconds: 10));
      final data = res.data;
      final url = data is Map ? data['url']?.toString() : null;
      final token = data is Map ? data['token']?.toString() : null;
      if (url == null || url.isEmpty || token == null || token.isEmpty) {
        state.value = GameMicState.off;
        return AppSettings.instance.t('gameMicUnavailable');
      }
      room = lk.Room(
        roomOptions: const lk.RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultAudioCaptureOptions: lk.AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          ),
          defaultAudioPublishOptions: lk.AudioPublishOptions(
            dtx: true,
            red: true,
          ),
        ),
      );
      listener = room.createListener();
      _attachListeners(room, listener);
      await room
          .connect(url, token,
              connectOptions: const lk.ConnectOptions(autoSubscribe: true))
          .timeout(const Duration(seconds: 15));
      _room = room;
      _listener = listener;
      room = null;
      listener = null;
      if (startMuted) {
        // Mikwo fèmen defo: okenn piblikasyon odyo jous ou peze.
        state.value = GameMicState.muted;
      } else {
        await _room!.localParticipant?.setMicrophoneEnabled(true);
        state.value = GameMicState.open;
      }
      _syncPresence();
      return null;
    } catch (e) {
      logError('game_mic_connect', e);
      await _disposeRoom(room, listener);
      _room = null;
      _listener = null;
      state.value = GameMicState.off;
      otherSpeaking.value = false;
      otherPresent.value = false;
      opponentMuted.value = false;
      iAmSpeaking.value = false;
      return AppSettings.instance.t('gameMicUnavailable');
    } finally {
      _busy = false;
    }
  }

  Future<String?> _setMuted(bool mute) async {
    final lp = _room?.localParticipant;
    if (lp == null) return null;
    if (!mute) {
      final permission = await Permission.microphone.request();
      if (!permission.isGranted) {
        return AppSettings.instance.t('gameMicPermission');
      }
    }
    _busy = true;
    // Signe a chanje touswit, apre sa LiveKit konfime.
    state.value = mute ? GameMicState.muted : GameMicState.open;
    try {
      await lp.setMicrophoneEnabled(!mute);
      return null;
    } catch (e) {
      logError('game_mic_toggle', e);
      state.value = mute ? GameMicState.open : GameMicState.muted;
      return AppSettings.instance.t('error');
    } finally {
      _busy = false;
    }
  }

  void _attachListeners(lk.Room room, lk.EventsListener<lk.RoomEvent> l) {
    l
      ..on<lk.ActiveSpeakersChangedEvent>((e) {
        final myIdentity = room.localParticipant?.identity;
        otherSpeaking.value = !opponentMuted.value &&
            e.speakers.any((p) => p.identity != myIdentity);
        iAmSpeaking.value = e.speakers.any((p) => p.identity == myIdentity);
        _syncPresence();
      })
      ..on<lk.ParticipantConnectedEvent>((_) => _syncPresence())
      ..on<lk.TrackSubscribedEvent>((e) {
        // Advèsè muet: nouvo tras odyo li a rete fèmen tou.
        if (opponentMuted.value && e.track is lk.RemoteAudioTrack) {
          unawaited(e.publication.disable());
        }
        _syncPresence();
      })
      ..on<lk.ParticipantDisconnectedEvent>((_) {
        otherSpeaking.value = false;
        _syncPresence();
      })
      ..on<lk.RoomDisconnectedEvent>((_) {
        state.value = GameMicState.off;
        otherSpeaking.value = false;
        otherPresent.value = false;
      });
  }

  void _syncPresence() {
    final room = _room;
    otherPresent.value = room != null && room.remoteParticipants.isNotEmpty;
  }

  /// Kite paj jwèt la / sesyon an fini: fèmen tout bagay.
  Future<void> disconnect() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    _sessionId = null;
    state.value = GameMicState.off;
    otherSpeaking.value = false;
    otherPresent.value = false;
    opponentMuted.value = false;
    iAmSpeaking.value = false;
    await _disposeRoom(room, listener);
  }

  Future<void> _disposeRoom(
      lk.Room? room, lk.EventsListener<lk.RoomEvent>? listener) async {
    try {
      await listener?.dispose();
    } catch (_) {}
    try {
      await room?.disconnect();
    } catch (_) {}
    try {
      await room?.dispose();
    } catch (_) {}
  }
}

/// Bouton mikwo a: signe klè louvri/fèmen, ti sèk vèt lè
/// advèsè a prezan, li bat lè advèsè a ap pale.
class GameVoiceButton extends StatelessWidget {
  const GameVoiceButton({
    super.key,
    required this.sessionId,
    this.compact = false,
  });

  final String sessionId;

  /// Katapilt: mikwo a chita anndan sèk zouti a deja — pa gen
  /// dezyèm sèk sipèpoze, pa gen ikòn ble muet advèsè a bò
  /// kote l (li te sipèpoze Mikwo/Rekòmanse), pa gen spinner
  /// ble. Sèlman ikòn mikwo a + ti pwen prezans vèt la.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final service = GameVoiceService.instance;
    final t = AppSettings.instance.t;
    return ValueListenableBuilder<GameMicState>(
      valueListenable: service.state,
      builder: (context, micState, _) {
        final mine = service.sessionId == sessionId;
        final effective = mine ? micState : GameMicState.off;
        final open = effective == GameMicState.open;
        final connecting = effective == GameMicState.connecting;
        final label = switch (effective) {
          GameMicState.open => t('gameMicClose'),
          GameMicState.muted => t('gameMicOpen'),
          GameMicState.connecting => t('gameMicConnecting'),
          GameMicState.off => t('gameMicOpen'),
        };
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: label,
              child: Padding(
                padding: EdgeInsets.only(right: compact ? 0 : 8),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Material(
                      color: compact
                          ? Colors.transparent
                          : open
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFD92D20).withValues(alpha: 0.12),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: connecting
                            ? null
                            : () async {
                                final error = await service.toggle(sessionId);
                                if (error != null && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(error)));
                                }
                              },
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: connecting
                              ? Padding(
                                  padding: const EdgeInsets.all(11),
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: compact
                                          ? Colors.white
                                          : const Color(0xFF2F7CF6)),
                                )
                              : Icon(
                                  open
                                      ? Icons.mic_rounded
                                      : Icons.mic_off_rounded,
                                  size: 22,
                                  color: open
                                      ? (compact
                                          ? const Color(0xFF4ADE80)
                                          : Colors.white)
                                      : const Color(0xFFD92D20),
                                ),
                        ),
                      ),
                    ),
                    // Advèsè a konekte sou mikwo a tou: ti pwen vèt,
                    // li vin gwo lè l ap pale.
                    if (mine && service.isConnected)
                      ValueListenableBuilder<bool>(
                        valueListenable: service.otherPresent,
                        builder: (context, present, _) => present
                            ? ValueListenableBuilder<bool>(
                                valueListenable: service.otherSpeaking,
                                builder: (context, speaking, _) => Positioned(
                                  right: -1,
                                  top: -1,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: speaking ? 15 : 11,
                                    height: speaking ? 15 : 11,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white, width: 2),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            ),
            // Muet advèsè a: ti bouton son bò mikwo a, sèlman
            // lè vwa jwèt la konekte.
            if (!compact && mine && service.isConnected)
              ValueListenableBuilder<bool>(
                valueListenable: service.opponentMuted,
                builder: (context, muted, _) => Semantics(
                  button: true,
                  label:
                      muted ? t('gameUnmuteOpponent') : t('gameMuteOpponent'),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: muted
                          ? const Color(0xFFD92D20).withValues(alpha: 0.12)
                          : const Color(0xFF2F7CF6).withValues(alpha: 0.12),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => service.toggleOpponentMute(),
                        child: SizedBox(
                          width: 42,
                          height: 42,
                          child: Icon(
                            muted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            size: 22,
                            color: muted
                                ? const Color(0xFFD92D20)
                                : const Color(0xFF2F7CF6),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Ansyen non an rete kòm alias (tès/kòd anvan brief la).
typedef GameMicButton = GameVoiceButton;
typedef GameMicService = GameVoiceService;
