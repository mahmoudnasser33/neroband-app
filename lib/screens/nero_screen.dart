import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/chat_message.dart';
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
  int _lastMsgCount = 0;
  int _lastMsgLen = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdate);
  }

  void _onControllerUpdate() {
    final msgs = widget.controller.messages;
    if (msgs.isEmpty) {
      _lastMsgCount = 0;
      _lastMsgLen = 0;
      return;
    }
    final count = msgs.length;
    final lastLen = msgs.last.text.length;
    if (count != _lastMsgCount || lastLen != _lastMsgLen) {
      _lastMsgCount = count;
      _lastMsgLen = lastLen;
      _scrollToBottom(instant: true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdate);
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
    setState(() {});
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

  void _scrollToBottom({bool instant = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (instant) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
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
    final isListening = ctrl.voiceState == NeroVoiceState.listening;
    final hasText = _textCtrl.text.trim().isNotEmpty;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    final String statusHint;
    switch (ctrl.voiceState) {
      case NeroVoiceState.listening:
        statusHint = s.tapToStop;
      case NeroVoiceState.thinking:
        statusHint = s.thinking;
      case NeroVoiceState.speaking:
        statusHint = s.speaking;
      case NeroVoiceState.idle:
        statusHint = s.tapToSpeak;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, keyboardOpen ? 8 : 14, 20, keyboardOpen ? 8 : 12),
      child: Column(
        children: [
          // Top Logo & Connection Status
          const NeroBandLogo(),
          SizedBox(height: keyboardOpen ? 2 : 6),
          if (!keyboardOpen)
            ConnectionBadge(
              state: ctrl.connectionState,
              strings: s,
              onTap: () => ctrl.setTab(3),
            ),

          // Compact notice banner when Gemini API key is not configured yet
          if (ctrl.geminiApiKey.isEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: c.warning.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: c.warning.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, color: c.warning, size: 17),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      s.apiKeyBanner,
                      style: TextStyle(fontSize: 11.5, color: c.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => ctrl.setTab(3),
                    child: Text(
                      s.addKeyBtn,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (!hasMessages) ...[
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.neroGreeting,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: keyboardOpen ? 22 : 30,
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
                                  fontSize: keyboardOpen ? 14 : 16,
                                  color: c.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<double>(
                                valueListenable: ctrl.soundLevelNotifier,
                                builder: (_, level, _) => NeuralOrb(
                                  state: ctrl.voiceState,
                                  size: keyboardOpen ? 112 : 196,
                                  soundLevel: level,
                                  onTap: _handleVoiceTap,
                                ),
                              ),
                              const SizedBox(height: 6),
                              if (isListening && ctrl.liveTranscript.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: c.cardBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: c.cyan.withValues(alpha: 0.6)),
                                  ),
                                  child: Text(
                                    ctrl.liveTranscript,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: c.textPrimary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isListening
                                      ? const Color(0xFF00F5D4)
                                          .withValues(alpha: 0.14)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(20),
                                  border: isListening
                                      ? Border.all(
                                          color: const Color(0xFF00F5D4)
                                              .withValues(alpha: 0.55),
                                        )
                                      : null,
                                ),
                                child: Text(
                                  isListening
                                      ? '${s.listening} • $statusHint'
                                      : statusHint,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: ctrl.voiceState ==
                                            NeroVoiceState.idle
                                        ? c.textPrimary
                                        : (isListening
                                            ? const Color(0xFF00F5D4)
                                            : c.cyan),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            // Sleek floating voice status pill + clear chat
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: c.cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isListening
                      ? const Color(0xFF00F5D4).withValues(alpha: 0.65)
                      : c.cardBorder,
                ),
              ),
              child: Row(
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: ctrl.soundLevelNotifier,
                    builder: (_, level, _) => NeuralOrb(
                      state: ctrl.voiceState,
                      size: 40,
                      soundLevel: level,
                      onTap: _handleVoiceTap,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isListening && ctrl.liveTranscript.isNotEmpty
                          ? ctrl.liveTranscript
                          : (isListening ? s.listening : statusHint),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isListening ? const Color(0xFF00F5D4) : c.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: s.clearChat,
                    icon: Icon(Icons.delete_sweep_outlined,
                        size: 20, color: c.textSecondary),
                    onPressed: ctrl.clearMessages,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // Streaming Gemini-style chat list
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: ctrl.messages.length,
                itemBuilder: (context, i) => _ChatBubble(
                  message: ctrl.messages[i],
                  sourcesLabel: s.sourcesLabel,
                  linkCopiedText: s.linkCopied,
                ),
              ),
            ),
          ],

          // Quick Shortcut Chips: خطواتي | مواعيدي (shown when no chat yet)
          if (!hasMessages) ...[
            Row(
              children: [
                Expanded(
                  child: _QuickChip(
                    icon: Icons.directions_walk_rounded,
                    label: s.mySteps,
                    onTap: () {
                      ctrl.sendPrompt(s.isArabic
                          ? 'خطواتي النهاردة كام؟'
                          : 'How many steps today?');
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
                      ctrl.sendPrompt(s.isArabic
                          ? 'إيه مواعيدي النهاردة؟'
                          : 'What is my schedule today?');
                      _scrollToBottom();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else
            const SizedBox(height: 6),

          // Input Bar: اكتب لنيرو... + Upgraded Interactive Mic/Send Button
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.cardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isListening
                    ? const Color(0xFF00F5D4).withValues(alpha: 0.7)
                    : c.cardBorder,
                width: isListening ? 1.4 : 1,
              ),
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
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _handleSend(),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: isListening ? s.listening : s.writeToNero,
                      hintStyle: TextStyle(color: c.textSecondary, fontSize: 14),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      isDense: true,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _handleSend,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isListening
                            ? const [Color(0xFFFF4D6D), Color(0xFFEF4444)]
                            : hasText
                                ? [c.cyan, c.primary]
                                : [c.primary, const Color(0xFF4F46E5)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: (isListening ? const Color(0xFFFF4D6D) : c.primary)
                              .withValues(alpha: isListening ? 0.55 : 0.35),
                          blurRadius: isListening ? 14 : 8,
                          spreadRadius: isListening ? 1.5 : 0,
                        ),
                      ],
                    ),
                    child: Icon(
                      hasText
                          ? Icons.arrow_upward_rounded
                          : (isListening
                              ? Icons.stop_rounded
                              : Icons.mic_rounded),
                      color: Colors.white,
                      size: 22,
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

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final String sourcesLabel;
  final String linkCopiedText;

  const _ChatBubble({
    required this.message,
    required this.sourcesLabel,
    required this.linkCopiedText,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    final isUser = message.isUser;

    return Align(
      alignment: isUser
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? c.primary
              : (message.isError
                  ? c.danger.withValues(alpha: 0.14)
                  : c.cardBg),
          borderRadius: BorderRadius.circular(18),
          border: isUser
              ? null
              : Border.all(
                  color: message.isError
                      ? c.danger.withValues(alpha: 0.6)
                      : c.cardBorder,
                ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.isStreaming && message.text.isEmpty)
              const _TypingDots()
            else
              SelectableText(
                message.text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isUser ? Colors.white : c.textPrimary,
                ),
              ),
            if (message.sources.isNotEmpty) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: c.divider),
              const SizedBox(height: 7),
              Text(
                sourcesLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: message.sources.map((src) {
                  return GestureDetector(
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: src.uri));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$linkCopiedText: ${src.title}'),
                            behavior: SnackBarBehavior.floating,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceAlt,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.public_rounded, size: 12, color: c.cyan),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              src.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nero;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = ((_ctrl.value - i * 0.2) % 1.0);
            final alpha = t < 0.5 ? (0.3 + t * 1.4) : (1.7 - t * 1.4);
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 4),
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: c.cyan.withValues(alpha: alpha.clamp(0.25, 1.0)),
                shape: BoxShape.circle,
              ),
            );
          }),
        );
      },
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
