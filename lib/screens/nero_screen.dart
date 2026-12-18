import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/connection_badge.dart';
import '../widgets/neroband_logo.dart';
import '../widgets/neural_orb.dart';

class NeroScreen extends StatefulWidget {
  final AppController controller;

  const NeroScreen({super.key, required this.controller});

  @override
  State<NeroScreen> createState() => _NeroScreenState();
}

class _NeroScreenState extends State<NeroScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      await _handleVoiceTap();
      return;
    }
    _textCtrl.clear();
    await widget.controller.sendPrompt(text);
    _scrollToBottom();
  }

  Future<void> _handleVoiceTap() async {
    final err = await widget.controller.toggleVoiceListening();
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final s = ctrl.s;
    final c = context.nero;
    final hasMessages = ctrl.messages.isNotEmpty;

    final String statusHint;
    switch (ctrl.voiceState) {
      case NeroVoiceState.listening:
        statusHint = ctrl.liveTranscript.isNotEmpty
            ? ctrl.liveTranscript
            : s.listening;
      case NeroVoiceState.thinking:
        statusHint = s.thinking;
      case NeroVoiceState.speaking:
        statusHint = s.speaking;
      case NeroVoiceState.idle:
        statusHint = s.tapToSpeak;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Column(
        children: [
          // Top Logo & Connection Status
          const NeroBandLogo(),
          const SizedBox(height: 6),
          ConnectionBadge(
            state: ctrl.connectionState,
            strings: s,
            onTap: () => ctrl.setTab(3),
          ),

          if (!hasMessages) ...[
            const Spacer(flex: 2),
            Text(
              s.neroGreeting,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.neroSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: c.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(flex: 2),
            NeuralOrb(
              state: ctrl.voiceState,
              size: 205,
              onTap: _handleVoiceTap,
            ),
            const SizedBox(height: 10),
            Text(
              statusHint,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: ctrl.voiceState == NeroVoiceState.idle
                    ? c.textPrimary
                    : c.cyan,
              ),
            ),
            const Spacer(flex: 3),
          ] else ...[
            const SizedBox(height: 12),
            // Compact orb bar + clear chat button
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: _handleVoiceTap,
                  child: Row(
                    children: [
                      NeuralOrb(
                        state: ctrl.voiceState,
                        size: 46,
                        onTap: _handleVoiceTap,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusHint,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: ctrl.voiceState == NeroVoiceState.idle
                              ? c.textSecondary
                              : c.cyan,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: ctrl.clearMessages,
                  child: Text(
                    s.clearChat,
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: ctrl.messages.length,
                itemBuilder: (context, i) {
                  final msg = ctrl.messages[i];
                  return Align(
                    alignment: msg.isUser
                        ? AlignmentDirectional.centerStart
                        : AlignmentDirectional.centerEnd,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.78,
                      ),
                      decoration: BoxDecoration(
                        color: msg.isUser ? c.primary : c.cardBg,
                        borderRadius: BorderRadius.circular(18),
                        border: msg.isUser
                            ? null
                            : Border.all(color: c.cardBorder),
                      ),
                      child: Text(
                        msg.text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: msg.isUser ? Colors.white : c.textPrimary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          // Quick Shortcut Chips: خطواتي | مواعيدي
          Row(
            children: [
              Expanded(
                child: _QuickChip(
                  icon: Icons.directions_walk_rounded,
                  label: s.mySteps,
                  onTap: () {
                    ctrl.sendPrompt(s.isArabic ? 'خطواتي النهاردة كام؟' : 'How many steps today?');
                    _scrollToBottom();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickChip(
                  icon: Icons.calendar_today_rounded,
                  label: s.mySchedule,
                  onTap: () {
                    ctrl.sendPrompt(s.isArabic ? 'إيه مواعيدي النهاردة؟' : 'What is my schedule today?');
                    _scrollToBottom();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Input Bar: اكتب لنيرو... + Blue Mic Button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.cardBorder),
              boxShadow: context.isDarkMode
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _handleSend(),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: s.writeToNero,
                      hintStyle: TextStyle(color: c.textSecondary, fontSize: 14),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      isDense: true,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _handleSend,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: ctrl.voiceState == NeroVoiceState.listening
                          ? c.heart
                          : c.primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      _textCtrl.text.trim().isNotEmpty
                          ? Icons.send_rounded
                          : (ctrl.voiceState == NeroVoiceState.listening
                              ? Icons.stop_rounded
                              : Icons.mic_rounded),
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return Material(
      color: c.cardBg,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: c.cardBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: c.textPrimary),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
