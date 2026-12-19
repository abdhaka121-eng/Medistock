import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MediStockAiChatPage extends StatefulWidget {
  const MediStockAiChatPage({super.key});
  @override
  State<MediStockAiChatPage> createState() => _MediStockAiChatPageState();
}

class _MediStockAiChatPageState extends State<MediStockAiChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, String>> _messages = [
    {'role': 'assistant', 'text': 'আসসালামু আলাইকুম! আমি MediStock AI সহকারী। MediStock ব্যবহার, স্টক ও ইনভয়েসের কাজ নিয়ে বাংলায় প্রশ্ন করতে পারেন।'}
  ];
  bool _sending = false;

  @override
  void dispose() { _input.dispose(); _scroll.dispose(); super.dispose(); }

  Future<void> _send() async {
    final question = _input.text.trim();
    if (question.isEmpty || _sending) return;
    setState(() { _messages.add({'role': 'user', 'text': question}); _input.clear(); _sending = true; });
    _scrollToBottom();
    try {
      final history = _messages.length > 12 ? _messages.sublist(_messages.length - 12) : _messages;
      final response = await Supabase.instance.client.functions.invoke(
        'medistock-ai-chat',
        body: {'messages': history.map((m) => {'role': m['role'], 'text': m['text']}).toList()},
      );
      final data = response.data;
      if (data is! Map || data['reply'] == null) {
        throw Exception(data is Map ? (data['error'] ?? 'উত্তর পাওয়া যায়নি।') : 'AI থেকে উত্তর পাওয়া যায়নি।');
      }
      if (!mounted) return;
      setState(() => _messages.add({'role': 'assistant', 'text': data['reply'].toString()}));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add({'role': 'assistant', 'text': 'দুঃখিত, এখন উত্তর পাওয়া যাচ্ছে না। পরে আবার চেষ্টা করুন।\n$e'}));
    } finally {
      if (mounted) { setState(() => _sending = false); _scrollToBottom(); }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Row(children: [
        CircleAvatar(radius: 17, child: Icon(Icons.auto_awesome, size: 19)),
        SizedBox(width: 10), Text('বাংলা AI Chat'),
      ])),
      body: Column(children: [
        Container(width: double.infinity, padding: const EdgeInsets.all(12),
          color: const Color(0xFFEAF5F5),
          child: const Text('MediStock AI সহকারীর সঙ্গে বাংলায় কথা বলুন',
            style: TextStyle(color: Color(0xFF176B70), fontWeight: FontWeight.w600))),
        Expanded(child: ListView.builder(
          controller: _scroll, padding: const EdgeInsets.all(14),
          itemCount: _messages.length + (_sending ? 1 : 0),
          itemBuilder: (context, index) {
            if (_sending && index == _messages.length) return const Align(
              alignment: Alignment.centerLeft,
              child: Padding(padding: EdgeInsets.all(10), child: Row(mainAxisSize: MainAxisSize.min,
                children: [SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10), Text('উত্তর তৈরি হচ্ছে...')])));
            final message = _messages[index];
            final isUser = message['role'] == 'user';
            return Align(alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(constraints: const BoxConstraints(maxWidth: 680),
                margin: const EdgeInsets.symmetric(vertical: 5),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(color: isUser ? const Color(0xFF087F8C) : const Color(0xFFF0F3F6),
                  borderRadius: BorderRadius.circular(16)),
                child: SelectableText(message['text'] ?? '',
                  style: TextStyle(color: isUser ? Colors.white : const Color(0xFF243B53), height: 1.45))));
          })),
        SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: TextField(controller: _input, minLines: 1, maxLines: 5,
              textInputAction: TextInputAction.send, onSubmitted: (_) => _send(),
              decoration: InputDecoration(hintText: 'আপনার প্রশ্ন বাংলায় লিখুন...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12)))),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded), tooltip: 'পাঠান'),
          ]))),
      ]),
    );
  }
}
