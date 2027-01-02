import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/backup/backup_service.dart';
import '../../../core/utils/responsive.dart';

class BackupScreen extends StatefulWidget {
  final BackupService backupService;

  const BackupScreen({super.key, required this.backupService});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _importCtrl = TextEditingController();
  bool _isProcessing = false;

  @override
  void dispose() {
    _importCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _exportBackup({required bool progressOnly}) async {
    setState(() => _isProcessing = true);
    try {
      final jsonStr = await widget.backupService.exportToJsonString(
        progressOnly: progressOnly,
      );
      final byteSize = utf8.encode(jsonStr).length;
      final previewSnippet = jsonStr.length > 1200
          ? '${jsonStr.substring(0, 1200)}\n...\n(Hiển thị rút gọn — nút Sao chép sẽ chép đủ toàn bộ ${_formatBytes(byteSize)})'
          : jsonStr;

      if (!mounted) return;
      final cs = Theme.of(context).colorScheme;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            progressOnly
                ? 'Sao lưu tiến độ thành công'
                : 'Xuất toàn bộ dữ liệu thành công',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dung lượng: ${_formatBytes(byteSize)} · Định dạng JSON 100% offline. Bấm Sao chép để lưu vào ghi chú hoặc chuyển sang máy khác:',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                height: 140,
                width: double.maxFinite,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    previewSnippet,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: jsonStr));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Đã sao chép JSON vào bộ nhớ tạm!')),
                );
                Navigator.pop(ctx);
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Sao chép JSON'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi xuất dữ liệu: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _previewAndRestore() async {
    final text = _importCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng dán nội dung JSON sao lưu')),
      );
      return;
    }

    try {
      final preview = widget.backupService.previewBackup(text);

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xem trước dữ liệu sao lưu'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (preview.isProgressOnly) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Bản sao lưu nhanh (chỉ tiến độ học · giữ nguyên từ điển)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ] else ...[
                Text('• Từ vựng: ${preview.headwordsCount}'),
                Text('• Cụm từ: ${preview.phrasesCount}'),
                Text('• Thẻ chủ đề: ${preview.tagsCount}'),
                Text('• Câu hỏi: ${preview.questionsCount}'),
              ],
              Text('• Tiến trình FSRS: ${preview.progressCount}'),
              Text('• Lịch sử ôn tập: ${preview.reviewEventsCount}'),
              Text('• Cài đặt & tiến độ kỹ năng: ${preview.userSettingsCount}'),
              if (preview.warnings.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...preview.warnings.map(
                  (w) => Text(
                    'Cảnh báo: $w',
                    style: const TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Chọn chế độ khôi phục:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, true), // Merge mode
              child: const Text('Hợp nhất (Merge)'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(ctx);
                final replaceConfirm = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Cảnh báo ghi đè'),
                    content: Text(
                      preview.isProgressOnly
                          ? 'Chế độ Thay thế sẽ ghi đè toàn bộ tiến độ học & cài đặt hiện tại (giữ nguyên bộ từ điển gốc). Tiếp tục?'
                          : 'Chế độ Thay thế (Replace) sẽ xóa toàn bộ dữ liệu hiện tại trước khi khôi phục. Tiếp tục?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Hủy'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Xác nhận Thay thế'),
                      ),
                    ],
                  ),
                );

                if (replaceConfirm == true) {
                  await _applyRestore(text, replaceMode: true);
                }
              },
              child: const Text('Thay thế (Replace)'),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        await _applyRestore(text, replaceMode: false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Nội dung JSON không hợp lệ: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _applyRestore(
    String jsonStr, {
    required bool replaceMode,
  }) async {
    setState(() => _isProcessing = true);
    try {
      await widget.backupService.restoreFromJsonString(
        jsonStr,
        replaceMode: replaceMode,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              replaceMode
                  ? 'Đã khôi phục (thay thế) dữ liệu thành công!'
                  : 'Đã hợp nhất dữ liệu thành công!',
            ),
            backgroundColor: Colors.green,
          ),
        );
        _importCtrl.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi khi khôi phục: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Sao lưu & Khôi phục')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveContainer(
            maxWidth: 800,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Export Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Xuất dữ liệu (Export)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Khuyên dùng "Sao lưu nhanh tiến độ" (chỉ vài chục KB, dễ sao chép) gồm toàn bộ FSRS, Ngữ pháp, Nghe/Nói, Đọc hiểu, Sổ viết & Cài đặt. Chỉ cần "Sao lưu đầy đủ" nếu bạn có thêm nhiều từ vựng/cụm từ tự tạo.',
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: _isProcessing
                                  ? null
                                  : () => _exportBackup(progressOnly: true),
                              icon: const Icon(Icons.bolt_rounded),
                              label: const Text('Sao lưu nhanh tiến độ (Nhẹ)'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _isProcessing
                                  ? null
                                  : () => _exportBackup(progressOnly: false),
                              icon: const Icon(Icons.download),
                              label: const Text('Sao lưu đầy đủ cả từ điển'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Import Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Khôi phục dữ liệu (Import)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hỗ trợ cả bản sao lưu nhanh tiến độ lẫn bản đầy đủ (v1–v3). Dán mã JSON vào ô bên dưới để xem trước và khôi phục.',
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _importCtrl,
                          maxLines: 6,
                          decoration: const InputDecoration(
                            hintText: 'Dán chuỗi JSON sao lưu vào đây...',
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _isProcessing ? null : _previewAndRestore,
                          icon: const Icon(Icons.upload),
                          label: const Text('Xem trước & Khôi phục'),
                        ),
                      ],
                    ),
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
