import 'brand.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'domain.dart';
import 'shared.dart';

final membersProvider = FutureProvider.autoDispose<List<Member>>(
  (ref) => ref.watch(apiProvider).users(),
);

class ManagementScreen extends ConsumerWidget {
  const ManagementScreen({required this.team, super.key});
  final bool team;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(apiProvider).user;
    final members = team ? ref.watch(membersProvider) : null;
    final categories = team ? null : ref.watch(categoriesProvider);
    final canEdit = team ? user?.owner == true : user?.canEdit == true;
    void reload() {
      if (team) {
        ref.invalidate(membersProvider);
      } else {
        ref.invalidate(categoriesProvider);
      }
    }

    Future<void> open({Member? member, Category? category}) async {
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => EditDialog(
          team: team,
          member: member,
          category: category,
          all: categories?.asData?.value ?? [],
        ),
      );
      if (saved == true && context.mounted) reload();
    }

    Widget loading() => const Center(child: CircularProgressIndicator());
    Widget error(Object e, StackTrace _) => Retry(e, reload);

    return Scaffold(
      appBar: AppBar(
        title: Text(team ? 'Team' : 'Categories'),
        actions: [
          IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: reload),
        ],
      ),
      floatingActionButton: canEdit && (team || categories?.asData != null)
          ? FloatingActionButton.extended(
              onPressed: () => open(),
              icon: const Icon(Icons.add),
              label: Text(team ? 'Member' : 'Category'),
            )
          : null,
      body: team
          ? members!.when(
              loading: loading,
              error: error,
              data: (items) => ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                children: [
                  for (final m in items)
                    ListTile(
                      tileColor: Theme.of(context).colorScheme.surface,
                      leading: TileIcon(
                        m.active ? Icons.person_outline : Icons.person_off_outlined,
                      ),
                      title: Text(m.name),
                      subtitle: Text(
                        '@${m.username}  ·  ${m.role}${m.active ? '' : '  ·  Disabled'}',
                      ),
                      trailing: m.owner ? null : const Icon(Icons.edit_outlined),
                      onTap: m.owner ? null : () => open(member: m),
                    ),
                ],
              ),
            )
          : categories!.when(
              loading: loading,
              error: error,
              data: (items) => items.isEmpty
                  ? const Center(child: Text('No categories yet'))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                      children: [
                        for (final category in items)
                          ListTile(
                            tileColor: Theme.of(context).colorScheme.surface,
                            leading: TileIcon(
                              category.parentId == null
                                  ? Icons.folder_outlined
                                  : Icons.subdirectory_arrow_right,
                            ),
                            title: Text(category.label(items)),
                            trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
                            onTap: canEdit ? () => open(category: category) : null,
                          ),
                      ],
                    ),
            ),
    );
  }
}

class EditDialog extends ConsumerStatefulWidget {
  const EditDialog({required this.team, required this.all, this.member, this.category, super.key});
  final bool team;
  final Member? member;
  final Category? category;
  final List<Category> all;
  @override
  ConsumerState<EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends ConsumerState<EditDialog> {
  late final name = TextEditingController(text: widget.member?.name ?? widget.category?.name);
  final username = TextEditingController();
  final password = TextEditingController();
  late String role = widget.member?.role ?? 'VIEWER';
  late bool active = widget.member?.active ?? true;
  String? parent;
  String? error;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final api = ref.read(apiProvider);
    final member = widget.member;
    final category = widget.category;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.team) {
        await api.saveUser(member, {
          'displayName': name.text,
          if (member == null) 'username': username.text,
          if (member == null || password.text.isNotEmpty) 'password': password.text,
          if (member == null || member.role != role) 'role': role,
          if (member != null) ...{'version': member.version, 'active': active},
        });
      } else {
        await api.saveCategory(category, {
          'name': name.text,
          if (category != null) 'version': category.version,
          if (category == null && parent != null) 'parentId': parent,
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        setState(() {
          error = errorText(e);
          busy = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final editing = member != null || widget.category != null;
    return AlertDialog(
      scrollable: true,
      title: Text('${editing ? 'Edit' : 'New'} ${widget.team ? 'member' : 'category'}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 14),
          if (widget.team) ...[
            if (member == null) ...[
              TextField(
                controller: username,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 14),
            ],
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: [
                for (final r in ['ADMIN', 'BILLING', 'VIEWER'])
                  DropdownMenuItem(value: r, child: Text(r)),
              ],
              onChanged: (value) => role = value!,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: member == null ? 'Password' : 'Reset password',
                helperText: member == null ? '12 to 128 characters' : 'Leave blank to keep it',
              ),
            ),
            if (member != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enabled'),
                value: active,
                onChanged: (value) => setState(() => active = value),
              ),
          ] else if (!editing)
            DropdownButtonFormField<String>(
              initialValue: '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Parent'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Top level')),
                for (final c in widget.all.where((c) => c.parentId == null))
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (value) => parent = value == '' ? null : value,
            ),
          if (error != null) Notice(error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: busy ? null : save, child: Text(busy ? 'Saving…' : 'Save')),
      ],
    );
  }
}
