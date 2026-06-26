import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';
import '../models/note.dart';
import '../services/ai_service.dart';
import '../services/notification_service.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';

class EditNoteScreen extends StatefulWidget {
  final Note? note;

  const EditNoteScreen({super.key, this.note});

  @override
  State<EditNoteScreen> createState() => _EditNoteScreenState();
}

class _EditNoteScreenState extends State<EditNoteScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late Color _selectedColor;
  late NoteCategory _selectedCategory;
  final AIService _aiService = AIService();
  bool _isLoadingAI = false;

  // Speech to text
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;

  // Reminders
  DateTime? _reminderDateTime;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.note?.title ?? '');
    _contentController = TextEditingController(text: widget.note?.content ?? '');
    _selectedColor = widget.note?.color ?? const Color(0xFFFDF7FF);
    _selectedCategory = widget.note?.category ?? NoteCategory.others;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _saveNote() {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty && content.isEmpty) {
      Navigator.pop(context);
      return;
    }

    final note = Note(
      id: widget.note?.id ?? const Uuid().v4(),
      title: title.isEmpty ? 'Untitled' : title,
      content: content,
      dateTime: DateTime.now(),
      color: _selectedColor,
      category: _selectedCategory,
      isPinned: widget.note?.isPinned ?? false,
      isArchived: widget.note?.isArchived ?? false,
    );

    // If a reminder is set, schedule it
    if (_reminderDateTime != null) {
      NotificationService().scheduleNotification(
        id: note.id.hashCode,
        title: "Reminder: ${note.title}",
        body: note.content.length > 50 ? "${note.content.substring(0, 47)}..." : note.content,
        scheduledDate: _reminderDateTime!,
      );
    }

    Navigator.pop(context, note);
  }

  Future<void> _pickReminder() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (pickedDate != null) {
      final TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (pickedTime != null) {
        setState(() {
          _reminderDateTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reminder set for ${DateFormat('MMM d, h:mm a').format(_reminderDateTime!)}')),
        );
      }
    }
  }

  Future<void> _listen() async {
    if (!_isListening) {
      var status = await Permission.microphone.request();
      if (status.isGranted) {
        bool available = await _speech.initialize();
        if (available) {
          setState(() => _isListening = true);
          _speech.listen(
            onResult: (val) => setState(() {
              if (val.recognizedWords.isNotEmpty) {
                _contentController.text += " ${val.recognizedWords}";
              }
            }),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission denied')),
        );
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  Future<void> _processAIRequest(Future<String> Function() aiCall) async {
    if (_contentController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter some text first')),
      );
      return;
    }

    setState(() => _isLoadingAI = true);
    try {
      final result = await aiCall();
      if (result.contains("Please set your Gemini API Key")) {
        _showApiKeyError();
      } else {
        _showAIResultDialog(result);
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}')),
      );
    } finally {
      setState(() => _isLoadingAI = false);
    }
  }

  void _showApiKeyError() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('API Key Missing'),
        content: const Text(
            'To use AI features, please add your Gemini API Key in lib/services/ai_service.dart.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showAIResultDialog(String result) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: Colors.deepPurple, size: 20),
                const SizedBox(width: 8),
                Text(
                  'AI Suggestion',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  result,
                  style: GoogleFonts.poppins(fontSize: 15, color: Colors.black87),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Discard'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      _contentController.text += "\n\n$result";
                      Navigator.pop(context);
                    },
                    child: const Text('Append'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showAIOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.summarize_outlined, color: Colors.deepPurple),
              title: Text('Summarize', style: GoogleFonts.poppins()),
              onTap: () {
                Navigator.pop(context);
                _processAIRequest(() => _aiService.summarize(_contentController.text));
              },
            ),
            ListTile(
              leading: const Icon(Icons.format_list_bulleted_rounded, color: Colors.deepPurple),
              title: Text('Key Points', style: GoogleFonts.poppins()),
              onTap: () {
                Navigator.pop(context);
                _processAIRequest(() async {
                  final points = await _aiService.generateBulletPoints(_contentController.text);
                  return points.join('\n');
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.spellcheck_rounded, color: Colors.deepPurple),
              title: Text('Fix Grammar', style: GoogleFonts.poppins()),
              onTap: () {
                Navigator.pop(context);
                _processAIRequest(() => _aiService.correctGrammar(_contentController.text));
              },
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _selectedColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.black87),
          onPressed: _saveNote,
        ),
        actions: [
          if (_isLoadingAI)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.deepPurple),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.auto_awesome_outlined, color: Colors.deepPurple),
              onPressed: _showAIOptions,
            ),
          IconButton(
            icon: Icon(
              _reminderDateTime != null ? Icons.notifications_active : Icons.notifications_none_rounded,
              color: _reminderDateTime != null ? Colors.deepPurple : Colors.black87,
            ),
            onPressed: _pickReminder,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.black87),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextField(
              controller: _titleController,
              maxLines: null,
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
              decoration: InputDecoration(
                hintText: 'Title',
                hintStyle: GoogleFonts.poppins(color: Colors.black26),
                border: InputBorder.none,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _contentController,
                maxLines: null,
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  color: Colors.black54,
                  height: 1.6,
                ),
                decoration: InputDecoration(
                  hintText: 'Start typing your amazing ideas...',
                  hintStyle: GoogleFonts.poppins(color: Colors.black26),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.5),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.palette_outlined),
                onPressed: _showColorPicker,
              ),
              IconButton(
                icon: const Icon(Icons.label_outline_rounded),
                onPressed: _showCategoryPicker,
              ),
              IconButton(
                icon: Icon(_isListening ? Icons.mic : Icons.mic_none_rounded, 
                     color: _isListening ? Colors.red : Colors.black87),
                onPressed: _listen,
              ),
              const Spacer(),
              if (_reminderDateTime != null)
                Text(
                  '🔔 ${DateFormat('h:mm a').format(_reminderDateTime!)}',
                  style: GoogleFonts.poppins(fontSize: 12, color: Colors.deepPurple, fontWeight: FontWeight.bold),
                )
              else
                Text(
                  'Ready to write',
                  style: GoogleFonts.poppins(fontSize: 12, color: Colors.black38),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showColorPicker() {
    final colors = [
      const Color(0xFFFDF7FF),
      const Color(0xFFE7EDFF),
      const Color(0xFFFFE9F3),
      const Color(0xFFFFF4DF),
      const Color(0xFFE8F5E9),
      const Color(0xFFF3E5F5),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Background Color', style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            SizedBox(
              height: 60,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: colors.length,
                itemBuilder: (context, index) => GestureDetector(
                  onTap: () {
                    setState(() => _selectedColor = colors[index]);
                    Navigator.pop(context);
                  },
                  child: Container(
                    width: 50,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: colors[index],
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCategoryPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: NoteCategory.values.map((cat) => ListTile(
            title: Text(cat.name.toUpperCase(), style: GoogleFonts.poppins(fontSize: 14)),
            onTap: () {
              setState(() => _selectedCategory = cat);
              Navigator.pop(context);
            },
          )).toList(),
        ),
      ),
    );
  }
}
