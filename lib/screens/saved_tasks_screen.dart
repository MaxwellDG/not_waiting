import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/saved_task.dart';
import '../models/call_config.dart';
import '../services/storage_service.dart';
import '../services/secure_local_store.dart';
import '../widgets/error_snackbar.dart';
import '../widgets/storage_error_view.dart';
import '../theme/app_theme.dart';

class SavedTasksScreen extends StatelessWidget {
  const SavedTasksScreen({super.key});

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) {
      if (diff.inHours == 0) return '${diff.inMinutes}m ago';
      return '${diff.inHours}h ago';
    }
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  Future<void> _confirmDelete(
      BuildContext context, StorageService storage, SavedTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('Remove "${task.name}" from saved tasks?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await storage.delete(task.id);
      } on SecureStorageException catch (e) {
        if (context.mounted) showErrorSnackBar(context, e.message);
      }
    }
  }

  Future<void> _rename(
      BuildContext context, StorageService storage, SavedTask task) async {
    final controller = TextEditingController(text: task.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename task'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Task name'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.trim().isNotEmpty) {
      try {
        await storage.rename(task.id, newName.trim());
      } on SecureStorageException catch (e) {
        if (context.mounted) showErrorSnackBar(context, e.message);
      }
    }
  }

  void _loadTask(BuildContext context, SavedTask task) {
    final config = context.read<CallConfig>();
    config.loadFromSavedTask(task);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved tasks'),
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      body: Consumer<StorageService>(
        builder: (context, storage, _) {
          if (!storage.loaded) {
            return const Center(child: CircularProgressIndicator());
          }

          if (storage.error != null) {
            return StorageErrorView(
              message: storage.error!,
              onRetry: storage.retry,
            );
          }

          if (storage.tasks.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bookmark_outline_rounded,
                    size: 56,
                    color: theme.colorScheme.onSurface.withOpacity(0.18),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No saved tasks yet',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.4),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Fill out the form and tap Save to store a task.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.3),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            itemCount: storage.tasks.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final task = storage.tasks[index];
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _loadTask(context, task),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.bookmark_rounded,
                            size: 18,
                            color: AppTheme.primaryColor.withOpacity(0.7),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.name,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                task.phoneNumber.isEmpty
                                    ? task.taskInstructions
                                    : task.phoneNumber,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface
                                      .withOpacity(0.45),
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _formatDate(task.createdAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color:
                                theme.colorScheme.onSurface.withOpacity(0.3),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 4),
                        PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurface.withOpacity(0.4),
                          ),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'load',
                              child: Row(children: [
                                Icon(Icons.upload_rounded, size: 16),
                                SizedBox(width: 10),
                                Text('Load into form'),
                              ]),
                            ),
                            const PopupMenuItem(
                              value: 'rename',
                              child: Row(children: [
                                Icon(Icons.edit_outlined, size: 16),
                                SizedBox(width: 10),
                                Text('Rename'),
                              ]),
                            ),
                            const PopupMenuDivider(),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 16,
                                    color: theme.colorScheme.error),
                                const SizedBox(width: 10),
                                Text('Delete',
                                    style: TextStyle(
                                        color: theme.colorScheme.error)),
                              ]),
                            ),
                          ],
                          onSelected: (action) {
                            final storage = context.read<StorageService>();
                            switch (action) {
                              case 'load':
                                _loadTask(context, task);
                              case 'rename':
                                _rename(context, storage, task);
                              case 'delete':
                                _confirmDelete(context, storage, task);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
