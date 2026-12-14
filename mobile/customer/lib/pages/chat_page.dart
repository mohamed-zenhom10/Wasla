import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:main/models/chat.dart';
import 'package:main/services/chat_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.shipmentId,
    this.groupId,
    this.readOnly = false,
  });

  final String shipmentId;
  final String? groupId;
  final bool readOnly;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _service = ChatService();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _picker = ImagePicker();

  bool get _isGroup => widget.groupId != null;
  String get _contextId => _isGroup ? widget.groupId! : widget.shipmentId;

  List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;
  bool _isClosed = false;
  String? _closedReason;
  Timer? _pollTimer;
  bool _loadingOlder = false;
  bool _hasMoreOlder = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final msgs = _isGroup
          ? await _service.getGroupMessages(_contextId)
          : await _service.getShipmentMessages(_contextId);
      final meta = _isGroup
          ? await _service.getGroupChatMeta(_contextId)
          : await _service.getShipmentChatMeta(_contextId);
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _isClosed = meta.isClosed;
        _closedReason = meta.closedReason;
        _isLoading = false;
      });
      if (!_isClosed) {
        _startPolling();
      }
      if (!_isGroup) {
        _service.markShipmentRead(_contextId).catchError((_) {});
      }
    } on ShipmentApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = _mapError(e.code);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  Future<void> _poll() async {
    if (!mounted || _isClosed) {
      return;
    }
    final lastId = _messages.isNotEmpty ? _messages.last.id : null;
    try {
      final newMsgs = _isGroup
          ? await _service.getGroupMessages(_contextId, after: lastId)
          : await _service.getShipmentMessages(_contextId, after: lastId);
      if (!mounted) return;

      // Check if chat is now closed via new messages or meta
      final meta = _isGroup
          ? await _service.getGroupChatMeta(_contextId)
          : await _service.getShipmentChatMeta(_contextId);
      if (mounted && meta.isClosed) {
        setState(() {
          _isClosed = true;
          _closedReason = meta.closedReason;
        });
        _pollTimer?.cancel();
        return;
      }

      // If chat was read-only and now becomes open (driver accepted), refresh UI
      if (widget.readOnly && !meta.isClosed) {
        // The backend will return open: true in meta when driver accepts
        // But ChatPage.readOnly is fixed from parent, so we don't change it
        // Parent will refresh when returning from chat page
      }

      if (newMsgs.isNotEmpty) {
        final existing = _messages.map((m) => m.id).toSet();
        final merged = [..._messages];
        for (final m in newMsgs) {
          if (!existing.contains(m.id)) {
            merged.add(m);
            existing.add(m.id);
          }
        }
        merged.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        if (mounted) setState(() => _messages = merged);
      }
    } catch (_) {}
  }

  void _onScroll() {
    if (_scrollController.position.pixels <= 80 &&
        !_loadingOlder &&
        _hasMoreOlder) {
      _loadOlder();
    }
  }

  Future<void> _loadOlder() async {
    if (_messages.isEmpty) return;
    _loadingOlder = true;
    final oldestId = _messages.first.id;
    try {
      final older = _isGroup
          ? await _service.getGroupMessages(_contextId, before: oldestId)
          : await _service.getShipmentMessages(_contextId, before: oldestId);
      if (!mounted) return;
      if (older.isEmpty) {
        _hasMoreOlder = false;
      } else {
        final existing = _messages.map((m) => m.id).toSet();
        final merged = [
          ...older.where((m) => !existing.contains(m.id)),
          ..._messages,
        ];
        merged.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        setState(() => _messages = merged);
      }
    } catch (_) {}
    _loadingOlder = false;
  }

  Future<void> _sendText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Message cannot be empty.')));
      return;
    }
    if (text.length > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Message must be 1000 characters or less.'),
        ),
      );
      return;
    }
    if (_isClosed) return;
    setState(() => _isSending = true);
    try {
      final msg = _isGroup
          ? await _service.sendGroupMessage(
              _contextId,
              type: 'text',
              content: text,
            )
          : await _service.sendShipmentMessage(
              _contextId,
              type: 'text',
              content: text,
            );
      if (!mounted) return;
      if (!_messages.any((m) => m.id == msg.id)) {
        setState(() => _messages = [..._messages, msg]);
      }
      _controller.clear();
    } on ShipmentApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_mapError(e.code))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _shareLocation() async {
    if (_isClosed) return;
    try {
      final permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission denied.')),
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      final msg = _isGroup
          ? await _service.sendGroupMessage(
              _contextId,
              type: 'location',
              lat: pos.latitude,
              lng: pos.longitude,
            )
          : await _service.sendShipmentMessage(
              _contextId,
              type: 'location',
              lat: pos.latitude,
              lng: pos.longitude,
            );
      if (!mounted) return;
      if (!_messages.any((m) => m.id == msg.id)) {
        setState(() => _messages = [..._messages, msg]);
      }
    } on ShipmentApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_mapError(e.code))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _uploadPhoto() async {
    if (_isClosed) return;
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final contentType = _contentType(file.name, bytes);
    if (contentType == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unsupported image type.')),
        );
      }
      return;
    }
    if (bytes.length > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Image must be under 5 MB.')),
        );
      }
      return;
    }
    try {
      final ChatMessage msg;
      if (_isGroup) {
        msg = await _service.uploadGroupPhoto(_contextId, bytes, contentType);
      } else {
        final url = await _service.uploadShipmentPhoto(
          _contextId,
          bytes,
          contentType,
        );
        msg = await _service.sendShipmentMessage(
          _contextId,
          type: 'image',
          content: url,
        );
      }
      if (!mounted) return;
      if (!_messages.any((m) => m.id == msg.id)) {
        setState(() => _messages = [..._messages, msg]);
      }
    } on ShipmentApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_mapError(e.code))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  String? _contentType(String name, Uint8List bytes) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50) {
      return 'image/png';
    }
    return null;
  }

  String _mapError(String code) {
    switch (code) {
      case 'NO_DRIVER_YET':
        return 'No driver has been assigned yet.';
      case 'CHAT_CLOSED':
        return 'This chat has been closed.';
      case 'IN_GROUP':
        return 'This shipment belongs to a grouped order. Use the group chat.';
      case 'INVALID_INPUT':
        return 'Invalid message.';
      case 'INVALID_IMAGE':
        return 'Invalid image.';
      case 'NOT_FOUND':
        return 'Chat not found.';
      default:
        return code;
    }
  }

  @override
  Widget build(BuildContext context) {
    // When readOnly is true, chat is not open yet (driver hasn't accepted)
    // Show read-only view: messages are visible but input bar is hidden
    final showInputBar = !widget.readOnly && !_isClosed;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isGroup ? 'Group chat' : 'Chat'),
        actions: widget.readOnly
            ? [
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(
                    child: Text(
                      'Read only',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ]
            : null,
      ),
      body: Column(
        children: [
          if (_isClosed)
            Container(
              width: double.infinity,
              color: Colors.grey.shade200,
              padding: const EdgeInsets.all(8),
              child: Text(
                _closedReason ?? 'Chat is closed',
                textAlign: TextAlign.center,
              ),
            ),
          if (widget.readOnly && !_isClosed)
            Container(
              width: double.infinity,
              color: Colors.blue.shade50,
              padding: const EdgeInsets.all(8),
              child: const Text(
                'Chat will become available once a driver accepts the shipment.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.blue),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : _messages.isEmpty
                ? const Center(child: Text('No messages yet.'))
                : ListView.builder(
                    controller: _scrollController,
                    itemCount: _messages.length,
                    itemBuilder: (ctx, i) => _buildMessage(_messages[i]),
                  ),
          ),
          if (showInputBar)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _shareLocation,
                    icon: const Icon(Icons.location_on),
                  ),
                  IconButton(
                    onPressed: _uploadPhoto,
                    icon: const Icon(Icons.photo),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        hintText: 'Type a message',
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _isSending ? null : _sendText,
                    icon: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessage(ChatMessage m) {
    final mine = m.isCustomer;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine ? AppColors.accent : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.messageType == 'text' && m.content != null) Text(m.content!),
            if (m.messageType == 'image' && m.content != null)
              Image.network(
                m.content!,
                width: 200,
                height: 200,
                fit: BoxFit.cover,
              ),
            if (m.messageType == 'location' && m.lat != null && m.lng != null)
              Text('Location: ${m.lat}, ${m.lng}'),
            const SizedBox(height: 4),
            Text(
              '${m.createdAt.toLocal()}${m.readByDriver || m.readByCustomer ? " · read" : ""}',
              style: const TextStyle(fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}
