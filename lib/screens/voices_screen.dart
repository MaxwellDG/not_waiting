import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/voice_profile.dart';
import '../services/voice_storage_service.dart';
import '../services/secure_local_store.dart';
import '../widgets/error_snackbar.dart';
import '../widgets/storage_error_view.dart';
import '../theme/app_theme.dart';
import 'create_voice_screen.dart';

class VoicesScreen extends StatelessWidget {
  const VoicesScreen({super.key});

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.month}/${dt.day}/${dt.year}';
  }

  String _clipSummary(VoiceProfile profile) {
    final parts = <String>[];
    if (profile.uploadedCount > 0) {
      parts.add('${profile.uploadedCount} uploaded');
    }
    if (profile.recordedCount > 0) {
      parts.add('${profile.recordedCount} recorded');
    }
    if (parts.isEmpty) return 'No clips';
    return parts.join(' · ');
  }

  Future<void> _confirmDelete(
      BuildContext context, VoiceStorageService service, VoiceProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete voice?'),
        content: Text('Remove "${profile.name}"? This cannot be undone.'),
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
        await service.delete(profile.id);
      } on SecureStorageException catch (e) {
        if (context.mounted) showErrorSnackBar(context, e.message);
      }
    }
  }

  Future<void> _rename(
      BuildContext context, VoiceStorageService service, VoiceProfile profile) async {
    final controller = TextEditingController(text: profile.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename voice'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Voice name'),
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
        await service.rename(profile.id, newName.trim());
      } on SecureStorageException catch (e) {
        if (context.mounted) showErrorSnackBar(context, e.message);
      }
    }
  }

  void _openCreateVoice(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<VoiceStorageService>(),
          child: const CreateVoiceScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Voices'),
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      body: Consumer<VoiceStorageService>(
        builder: (context, service, _) {
          if (!service.loaded) {
            return const Center(child: CircularProgressIndicator());
          }

          if (service.error != null) {
            return StorageErrorView(
              message: service.error!,
              onRetry: service.retry,
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              // ── Create a voice button ──
              _CreateVoiceButton(onTap: () => _openCreateVoice(context)),
              const SizedBox(height: 20),

              if (service.profiles.isEmpty) ...[
                const SizedBox(height: 48),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.mic_none_rounded,
                        size: 52,
                        color: theme.colorScheme.onSurface.withOpacity(0.18),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'No voices yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withOpacity(0.4),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Create a voice above to get started.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withOpacity(0.3),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Text(
                  'My voices',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.45),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 10),
                ...service.profiles.map((profile) {
                  final isSelected = service.selectedId == profile.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _VoiceCard(
                      profile: profile,
                      isSelected: isSelected,
                      clipSummary: _clipSummary(profile),
                      dateLabel: _formatDate(profile.createdAt),
                      onTap: () async {
                        try {
                          await service.select(profile.id);
                        } on SecureStorageException catch (e) {
                          if (context.mounted) {
                            showErrorSnackBar(context, e.message);
                          }
                        }
                      },
                      onRename: () => _rename(context, service, profile),
                      onDelete: () => _confirmDelete(context, service, profile),
                    ),
                  );
                }),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ── Create voice button ────────────────────────────────────

class _CreateVoiceButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CreateVoiceButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            border: Border.all(
              color: AppTheme.primaryColor.withOpacity(0.35),
              width: 1.5,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: AppTheme.primaryColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Create a voice',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryColor,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Upload clips or record your voice',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.45),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: AppTheme.primaryColor.withOpacity(0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Voice card ─────────────────────────────────────────────

class _VoiceCard extends StatelessWidget {
  final VoiceProfile profile;
  final bool isSelected;
  final String clipSummary;
  final String dateLabel;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _VoiceCard({
    required this.profile,
    required this.isSelected,
    required this.clipSummary,
    required this.dateLabel,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isSelected
            ? const BorderSide(color: AppTheme.primaryColor, width: 2)
            : BorderSide(
                color: theme.colorScheme.outlineVariant.withOpacity(0.5),
                width: 1,
              ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor.withOpacity(0.12)
                      : theme.colorScheme.onSurface.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 20,
                  color: isSelected
                      ? AppTheme.primaryColor
                      : theme.colorScheme.onSurface.withOpacity(0.35),
                ),
              ),
              const SizedBox(width: 14),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            profile.name,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: isSelected
                                  ? AppTheme.primaryColor
                                  : null,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isSelected)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Active',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$clipSummary · $dateLabel',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withOpacity(0.4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              // Menu
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurface.withOpacity(0.4),
                ),
                onSelected: (action) {
                  switch (action) {
                    case 'select':
                      onTap();
                    case 'rename':
                      onRename();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'select',
                    child: Row(children: [
                      Icon(Icons.check_circle_outline_rounded, size: 16),
                      SizedBox(width: 10),
                      Text('Set as active'),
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
                          color: Theme.of(context).colorScheme.error),
                      const SizedBox(width: 10),
                      Text('Delete',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
