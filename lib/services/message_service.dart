class MessageService {
  final Map<String, SecureMessage> _messageQueue = {};
  final Map<String, DeliveryReceipt> _deliveryReceipts = {};

  SecureMessage encryptMessage({
    required String messageId,
    required String content,
    required String senderId,
    required String recipientId,
    required String encryptionKey,
  }) {
    final encryptedContent = _encrypt(content, encryptionKey);
    
    final message = SecureMessage(
      messageId: messageId,
      senderId: senderId,
      recipientId: recipientId,
      encryptedContent: encryptedContent,
      encryptionKeyId: encryptionKey,
      timestamp: DateTime.now(),
      isEncrypted: true,
    );
    
    _messageQueue[messageId] = message;
    return message;
  }

  DecryptionResult decryptMessage({
    required SecureMessage message,
    required String decryptionKey,
  }) {
    if (!message.isEncrypted) {
      return DecryptionResult(
        success: true,
        decryptedContent: message.encryptedContent,
        message: 'Message was not encrypted',
      );
    }

    if (message.encryptionKeyId != decryptionKey) {
      return DecryptionResult(
        success: false,
        decryptedContent: null,
        message: 'Decryption key mismatch',
      );
    }

    final decryptedContent = _decrypt(message.encryptedContent, decryptionKey);
    
    return DecryptionResult(
      success: true,
      decryptedContent: decryptedContent,
      message: 'Message decrypted successfully',
    );
  }

  DeliveryResult deliverMessage({
    required SecureMessage message,
    required String recipientId,
  }) {
    if (message.recipientId != recipientId) {
      return DeliveryResult(
        success: false,
        deliveryTime: DateTime.now(),
        message: 'Recipient mismatch',
      );
    }

    final receipt = DeliveryReceipt(
      receiptId: 'rcpt_${DateTime.now().millisecondsSinceEpoch}',
      messageId: message.messageId,
      recipientId: recipientId,
      deliveryTime: DateTime.now(),
      status: DeliveryStatus.delivered,
    );

    _deliveryReceipts[receipt.receiptId] = receipt;
    _messageQueue.remove(message.messageId);

    return DeliveryResult(
      success: true,
      deliveryTime: receipt.deliveryTime,
      message: 'Message delivered successfully',
      receiptId: receipt.receiptId,
    );
  }

  String _encrypt(String content, String key) {
    final bytes = content.codeUnits;
    final keyBytes = key.codeUnits;
    final encrypted = <int>[];
    
    for (int i = 0; i < bytes.length; i++) {
      encrypted.add(bytes[i] ^ keyBytes[i % keyBytes.length]);
    }
    
    return String.fromCharCodes(encrypted);
  }

  String _decrypt(String encryptedContent, String key) {
    return _encrypt(encryptedContent, key);
  }

  SecureMessage? getMessage(String messageId) {
    return _messageQueue[messageId];
  }

  List<SecureMessage> getPendingMessages(String recipientId) {
    return _messageQueue.values
        .where((msg) => msg.recipientId == recipientId)
        .toList();
  }

  DeliveryReceipt? getReceipt(String receiptId) {
    return _deliveryReceipts[receiptId];
  }

  List<DeliveryReceipt> getRecipientReceipts(String recipientId) {
    return _deliveryReceipts.values
        .where((rcpt) => rcpt.recipientId == recipientId)
        .toList();
  }

  MessageDeliveryStats getDeliveryStats() {
    final total = _deliveryReceipts.length;
    final delivered = _deliveryReceipts.values
        .where((r) => r.status == DeliveryStatus.delivered)
        .length;
    final failed = _deliveryReceipts.values
        .where((r) => r.status == DeliveryStatus.failed)
        .length;
    final pending = _deliveryReceipts.values
        .where((r) => r.status == DeliveryStatus.pending)
        .length;

    return MessageDeliveryStats(
      totalMessages: total,
      deliveredMessages: delivered,
      failedMessages: failed,
      pendingMessages: pending,
      successRate: total > 0 ? delivered / total : 0.0,
    );
  }
}

class SecureMessage {
  final String messageId;
  final String senderId;
  final String recipientId;
  final String encryptedContent;
  final String encryptionKeyId;
  final DateTime timestamp;
  final bool isEncrypted;

  SecureMessage({
    required this.messageId,
    required this.senderId,
    required this.recipientId,
    required this.encryptedContent,
    required this.encryptionKeyId,
    required this.timestamp,
    required this.isEncrypted,
  });

  SecureMessage copyWith({
    String? messageId,
    String? senderId,
    String? recipientId,
    String? encryptedContent,
    String? encryptionKeyId,
    DateTime? timestamp,
    bool? isEncrypted,
  }) {
    return SecureMessage(
      messageId: messageId ?? this.messageId,
      senderId: senderId ?? this.senderId,
      recipientId: recipientId ?? this.recipientId,
      encryptedContent: encryptedContent ?? this.encryptedContent,
      encryptionKeyId: encryptionKeyId ?? this.encryptionKeyId,
      timestamp: timestamp ?? this.timestamp,
      isEncrypted: isEncrypted ?? this.isEncrypted,
    );
  }
}

class DecryptionResult {
  final bool success;
  final String? decryptedContent;
  final String message;

  DecryptionResult({
    required this.success,
    this.decryptedContent,
    required this.message,
  });
}

class DeliveryResult {
  final bool success;
  final DateTime deliveryTime;
  final String message;
  final String? receiptId;

  DeliveryResult({
    required this.success,
    required this.deliveryTime,
    required this.message,
    this.receiptId,
  });
}

class DeliveryReceipt {
  final String receiptId;
  final String messageId;
  final String recipientId;
  final DateTime deliveryTime;
  final DeliveryStatus status;

  DeliveryReceipt({
    required this.receiptId,
    required this.messageId,
    required this.recipientId,
    required this.deliveryTime,
    required this.status,
  });
}

enum DeliveryStatus { pending, delivered, failed }

class MessageDeliveryStats {
  final int totalMessages;
  final int deliveredMessages;
  final int failedMessages;
  final int pendingMessages;
  final double successRate;

  MessageDeliveryStats({
    required this.totalMessages,
    required this.deliveredMessages,
    required this.failedMessages,
    required this.pendingMessages,
    required this.successRate,
  });
}
