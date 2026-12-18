class ChatSource {
  final String title;
  final String uri;

  const ChatSource({required this.title, required this.uri});
}

class ChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<ChatSource> sources;
  final bool isStreaming;
  final bool isError;

  const ChatMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.sources = const [],
    this.isStreaming = false,
    this.isError = false,
  });

  ChatMessage copyWith({
    String? text,
    List<ChatSource>? sources,
    bool? isStreaming,
    bool? isError,
  }) {
    return ChatMessage(
      id: id,
      text: text ?? this.text,
      isUser: isUser,
      timestamp: timestamp,
      sources: sources ?? this.sources,
      isStreaming: isStreaming ?? this.isStreaming,
      isError: isError ?? this.isError,
    );
  }
}
