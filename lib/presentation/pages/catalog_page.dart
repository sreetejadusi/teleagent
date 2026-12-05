import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../domain/entities/contact_entity.dart';
import '../blocs/contacts/contacts_bloc.dart';
import '../widgets/empty_state_view.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ContactsBloc, ContactsState>(
      listener: (context, state) {
        if (state.statusMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.statusMessage!)),
          );
          context
              .read<ContactsBloc>()
              .add(const ClearContactsBannerMessage());
        }
      },
      builder: (context, state) {
        final inMultiSelect = state.selectedIds.isNotEmpty;

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: Column(
            children: [
              if (inMultiSelect)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${state.selectedIds.length} selected',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => context
                              .read<ContactsBloc>()
                              .add(const SelectAllFilteredContacts()),
                          child: const Text('Select All'),
                        ),
                        IconButton(
                          tooltip: 'Bulk Tag',
                          onPressed: () => _showBulkTagDialog(context),
                          icon: const Icon(
                            Icons.label_outline_rounded,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bulk Delete',
                          onPressed: () => _confirmBulkDelete(context, state),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.danger,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancel Selection',
                          onPressed: () => context
                              .read<ContactsBloc>()
                              .add(const ClearContactSelection()),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _StatPill(
                          label: 'Total',
                          value: '${state.totalCount}',
                        ),
                        const SizedBox(width: 8),
                        _StatPill(
                          label: 'Callable',
                          value: '${state.callableCount}',
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 8),
                        _StatPill(
                          label: 'DNC',
                          value: '${state.dncCount}',
                          color: AppColors.danger,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchController,
                      onChanged: (q) => context
                          .read<ContactsBloc>()
                          .add(SearchContactsChanged(q)),
                      decoration: InputDecoration(
                        hintText: 'Search by name, phone, or tag...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  context
                                      .read<ContactsBloc>()
                                      .add(const SearchContactsChanged(''));
                                },
                                icon: const Icon(Icons.close_rounded),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _DncChip(
                            label: 'All',
                            selected: state.dncFilter == DncFilter.all,
                            onTap: () => context
                                .read<ContactsBloc>()
                                .add(const DncFilterChanged(DncFilter.all)),
                          ),
                          const SizedBox(width: 8),
                          _DncChip(
                            label: 'Callable',
                            selected: state.dncFilter == DncFilter.callableOnly,
                            onTap: () => context.read<ContactsBloc>().add(
                                const DncFilterChanged(DncFilter.callableOnly)),
                          ),
                          const SizedBox(width: 8),
                          _DncChip(
                            label: 'DNC Only',
                            selected: state.dncFilter == DncFilter.dncOnly,
                            onTap: () => context
                                .read<ContactsBloc>()
                                .add(const DncFilterChanged(DncFilter.dncOnly)),
                          ),
                          ...state.availableTags.map(
                            (tag) => Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: ChoiceChip(
                                label: Text('#$tag'),
                                selected: state.selectedTag == tag,
                                onSelected: (_) => context.read<ContactsBloc>().add(
                                      TagFilterChanged(
                                        state.selectedTag == tag ? null : tag,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: state.filteredContacts.isEmpty
                    ? EmptyStateView(
                        icon: Icons.contacts_rounded,
                        title: state.allContacts.isEmpty
                            ? 'Your Customer Catalog Is Empty'
                            : 'No Matching Contacts',
                        subtitle: state.allContacts.isEmpty
                            ? 'Import a CSV spreadsheet, paste bulk numbers, or add a customer manually.'
                            : 'Adjust your search query or DNC/tag filters.',
                        actionLabel:
                            state.allContacts.isEmpty ? 'Add Contacts' : null,
                        onAction: state.allContacts.isEmpty
                            ? () => _showAddOptionsSheet(context)
                            : null,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: state.filteredContacts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final contact = state.filteredContacts[idx];
                          final selected =
                              state.selectedIds.contains(contact.id);
                          return _ContactCard(
                            contact: contact,
                            selected: selected,
                            inMultiSelect: inMultiSelect,
                            onTap: () {
                              if (inMultiSelect) {
                                context
                                    .read<ContactsBloc>()
                                    .add(ToggleContactSelection(contact.id));
                              }
                            },
                            onLongPress: () => context
                                .read<ContactsBloc>()
                                .add(ToggleContactSelection(contact.id)),
                            onToggleDnc: (val) => context
                                .read<ContactsBloc>()
                                .add(ToggleContactDnc(contact.id, val)),
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showAddOptionsSheet(context),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text(
              'Add Contacts',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddOptionsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Add Customers to Catalog',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(Icons.upload_file_rounded,
                        color: AppColors.primary),
                  ),
                  title: const Text(
                    'CSV Import',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Auto-detects Name, Phone Number & Tag/Notes columns',
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _importCsvFile(context);
                  },
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(Icons.content_paste_go_rounded,
                        color: AppColors.primary),
                  ),
                  title: const Text(
                    'Bulk Paste Numbers',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Paste comma or newline-separated phone numbers',
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showBulkPasteDialog(context);
                  },
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(Icons.person_add_rounded,
                        color: AppColors.primary),
                  ),
                  title: const Text(
                    'Single Manual Entry',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Add one customer with name & tags'),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showSingleEntryDialog(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _importCsvFile(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
    );
    final file = result?.files.firstOrNull;
    if (file == null || file.path == null || !context.mounted) return;
    final content = await File(file.path!).readAsString();
    if (!context.mounted) return;
    context.read<ContactsBloc>().add(ImportContactsCsv(content));
  }

  Future<void> _showBulkPasteDialog(BuildContext context) async {
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _BulkPasteDialog(),
    );
    if (raw != null && raw.trim().isNotEmpty && context.mounted) {
      context.read<ContactsBloc>().add(ImportContactsBulkPaste(raw));
    }
  }

  Future<void> _showSingleEntryDialog(BuildContext context) async {
    final entry = await showDialog<
        ({String name, String phone, List<String> tags, String notes})>(
      context: context,
      builder: (_) => const _SingleEntryDialog(),
    );
    if (entry != null && context.mounted) {
      context.read<ContactsBloc>().add(
            AddSingleContact(
              name: entry.name,
              phoneNumber: entry.phone,
              tags: entry.tags,
              notes: entry.notes,
            ),
          );
    }
  }

  Future<void> _showBulkTagDialog(BuildContext context) async {
    final tag = await showDialog<String>(
      context: context,
      builder: (_) => const _BulkTagDialog(),
    );
    if (tag != null && tag.isNotEmpty && context.mounted) {
      context.read<ContactsBloc>().add(BulkTagContacts(tag));
    }
  }

  Future<void> _confirmBulkDelete(
    BuildContext context,
    ContactsState state,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Selected Contacts?'),
        content: Text(
          'Remove ${state.selectedIds.length} selected contact(s) from local storage?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      context.read<ContactsBloc>().add(const BulkDeleteContacts());
    }
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _StatPill({
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DncChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DncChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final ContactEntity contact;
  final bool selected;
  final bool inMultiSelect;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<bool> onToggleDnc;

  const _ContactCard({
    required this.contact,
    required this.selected,
    required this.inMultiSelect,
    required this.onTap,
    required this.onLongPress,
    required this.onToggleDnc,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected
              ? AppColors.primary
              : Theme.of(context).colorScheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              if (inMultiSelect) ...[
                Checkbox(
                  value: selected,
                  activeColor: AppColors.primary,
                  onChanged: (_) => onTap(),
                ),
              ] else ...[
                CircleAvatar(
                  backgroundColor: contact.isDnc
                      ? AppColors.dangerSoft
                      : AppColors.primarySoft,
                  child: Text(
                    contact.displayName.characters.first.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: contact.isDnc
                          ? AppColors.danger
                          : AppColors.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.displayName,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        decoration:
                            contact.isDnc ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${PhoneNormalizer.formatDisplay(contact.phoneNumber)} • ${contact.callHistoryCount} call(s)',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (contact.tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: contact.tags.map((t) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLow,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              t,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'DNC',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                  Switch.adaptive(
                    value: contact.isDnc,
                    activeTrackColor: AppColors.danger,
                    onChanged: onToggleDnc,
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

class _BulkPasteDialog extends StatefulWidget {
  const _BulkPasteDialog();

  @override
  State<_BulkPasteDialog> createState() => _BulkPasteDialogState();
}

class _BulkPasteDialogState extends State<_BulkPasteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Bulk Paste Numbers'),
      content: TextField(
        controller: _controller,
        maxLines: 7,
        decoration: const InputDecoration(
          hintText:
              'Paste numbers separated by commas or newlines:\n\n+91 98765 43210\nRavi Kumar, 9876501234, VIP',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Import'),
        ),
      ],
    );
  }
}

class _SingleEntryDialog extends StatefulWidget {
  const _SingleEntryDialog();

  @override
  State<_SingleEntryDialog> createState() => _SingleEntryDialogState();
}

class _SingleEntryDialogState extends State<_SingleEntryDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _tagsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Customer'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Customer Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number *',
                hintText: '+91 98765 43210',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tagsCtrl,
              decoration: const InputDecoration(
                labelText: 'Tags (comma separated)',
                hintText: 'VIP, Lead',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final phone = _phoneCtrl.text.trim();
            if (phone.isEmpty) return;
            final tags = _tagsCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            Navigator.of(context).pop((
              name: _nameCtrl.text,
              phone: phone,
              tags: tags,
              notes: _notesCtrl.text,
            ));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _BulkTagDialog extends StatefulWidget {
  const _BulkTagDialog();

  @override
  State<_BulkTagDialog> createState() => _BulkTagDialogState();
}

class _BulkTagDialogState extends State<_BulkTagDialog> {
  final _tagCtrl = TextEditingController();

  @override
  void dispose() {
    _tagCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Tag to Selected'),
      content: TextField(
        controller: _tagCtrl,
        decoration: const InputDecoration(
          labelText: 'Tag Name',
          hintText: 'e.g. FollowUp',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_tagCtrl.text.trim()),
          child: const Text('Apply Tag'),
        ),
      ],
    );
  }
}
