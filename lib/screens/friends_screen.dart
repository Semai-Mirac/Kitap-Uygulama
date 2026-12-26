import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../models/social.dart';
import '../services/social_repo.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final TextEditingController _codeController = TextEditingController();
  late final Stream<List<FriendProfile>> _friendsStream;
  late final Stream<List<FriendRequest>> _incomingStream;
  late final Stream<List<FriendRequest>> _outgoingStream;
  late final Stream<List<BlockedUser>> _blockedStream;

  String _myInviteCode = '';
  bool _sending = false;
  final Set<String> _busyRequestIds = <String>{};

  @override
  void initState() {
    super.initState();
    final uid = SocialRepo.currentUid;
    if (uid != null && uid.isNotEmpty) {
      _myInviteCode = SocialRepo.cachedInviteCodeFor(uid);
      SocialRepo.syncUserProfile().then((synced) {
        if (mounted && synced != _myInviteCode) {
          setState(() => _myInviteCode = synced);
        }
      }).catchError((_) {});
    }

    _friendsStream = SocialRepo.watchFriends();
    _incomingStream = SocialRepo.watchIncomingRequests();
    _outgoingStream = SocialRepo.watchOutgoingRequests();
    _blockedStream = SocialRepo.watchBlockedUsers();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _copyMyCode() async {
    if (_myInviteCode.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _myInviteCode));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Davet kodun panoya kopyalandı.')),
      );
  }

  Future<void> _sendRequest() async {
    if (_sending) return;
    final raw = _codeController.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Lütfen arkadaşının davet kodunu yaz.')),
        );
      return;
    }

    setState(() => _sending = true);
    try {
      await SocialRepo.sendFriendRequestByCode(raw);
      _codeController.clear();
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Arkadaşlık isteği gönderildi.')),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<void> _respondToRequest(FriendRequest req, {required bool accept}) async {
    if (_busyRequestIds.contains(req.id)) return;
    setState(() => _busyRequestIds.add(req.id));
    try {
      if (accept) {
        await SocialRepo.acceptFriendRequest(req);
      } else {
        await SocialRepo.rejectFriendRequest(req);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              accept
                  ? '${req.fromName} arkadaş listene eklendi.'
                  : 'İstek reddedildi.',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('İşlem başarısız: $e')));
    } finally {
      if (mounted) {
        setState(() => _busyRequestIds.remove(req.id));
      }
    }
  }

  Future<void> _confirmRemoveFriend(FriendProfile friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        title: Text('Arkadaşlıktan çıkar', style: serif(24)),
        content: Text(
          '${friend.name} arkadaş listenden çıkarılsın mı?',
          style: const TextStyle(color: parchment),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç', style: TextStyle(color: muted)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent.shade200,
              foregroundColor: ink,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Çıkar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await SocialRepo.removeFriend(friend.uid);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${friend.name} arkadaş listenden çıkarıldı.')),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('İşlem başarısız: $e')));
    }
  }

  Future<void> _showBlockedUsersSheet(List<BlockedUser> blocked) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ink,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Engellenen kullanıcılar', style: serif(24)),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: blocked.length,
                    itemBuilder: (context, index) {
                      final user = blocked[index];
                      return Card(
                        color: panel,
                        child: ListTile(
                          title: Text(user.name),
                          trailing: TextButton(
                            onPressed: () async {
                              await SocialRepo.unblockUser(user.uid);
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                            },
                            child: const Text(
                              'Engeli kaldır',
                              style: TextStyle(color: gold),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Arkadaşlar', style: serif(30)),
        actions: [
          StreamBuilder<List<BlockedUser>>(
            stream: _blockedStream,
            builder: (context, snapshot) {
              final blocked = snapshot.data ?? const <BlockedUser>[];
              if (blocked.isEmpty) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(Icons.block_outlined, color: muted),
                tooltip: 'Engellenen kullanıcılar (${blocked.length})',
                onPressed: () => _showBlockedUsersSheet(blocked),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: gold.withValues(alpha: 0.32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Senin Davet Kodun',
                  style: serif(20).copyWith(color: gold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'E-posta adresin paylaşılmaz; güvendiğin okurlar seni yalnızca bu kodla ekleyebilir.',
                  style: TextStyle(color: muted, fontSize: 12.5, height: 1.38),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: gold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: SelectableText(
                          _myInviteCode.isEmpty ? '••••••••' : _myInviteCode,
                          style: const TextStyle(
                            color: parchment,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: ink,
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: _myInviteCode.isEmpty ? null : _copyMyCode,
                      icon: const Icon(Icons.copy_outlined, size: 17),
                      label: const Text('Kopyala'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kod ile Arkadaş Ekle', style: serif(20)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeController,
                        enabled: !_sending,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(16),
                        ],
                        onSubmitted: (_) => _sendRequest(),
                        decoration: const InputDecoration(
                          hintText: 'Örn. K7M4P9X2',
                          fillColor: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: ink,
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: _sending ? null : _sendRequest,
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ink,
                              ),
                            )
                          : const Text('İstek gönder'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          StreamBuilder<List<FriendRequest>>(
            stream: _incomingStream,
            builder: (context, snapshot) {
              final incoming = snapshot.data ?? const <FriendRequest>[];
              if (incoming.isEmpty) return const SizedBox.shrink();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gelen İstekler (${incoming.length})',
                    style: serif(22).copyWith(color: gold),
                  ),
                  const SizedBox(height: 8),
                  for (final req in incoming)
                    Card(
                      color: panel,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: ink,
                              child: Text(
                                req.fromName.characters.first.toUpperCase(),
                                style: const TextStyle(color: gold),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                req.fromName,
                                style: const TextStyle(
                                  color: parchment,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            TextButton(
                              onPressed: _busyRequestIds.contains(req.id)
                                  ? null
                                  : () => _respondToRequest(
                                        req,
                                        accept: false,
                                      ),
                              child: const Text(
                                'Reddet',
                                style: TextStyle(color: muted),
                              ),
                            ),
                            const SizedBox(width: 4),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: gold,
                                foregroundColor: ink,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: _busyRequestIds.contains(req.id)
                                  ? null
                                  : () => _respondToRequest(
                                        req,
                                        accept: true,
                                      ),
                              child: const Text('Kabul et'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
              );
            },
          ),
          StreamBuilder<List<FriendRequest>>(
            stream: _outgoingStream,
            builder: (context, snapshot) {
              final outgoing = snapshot.data ?? const <FriendRequest>[];
              if (outgoing.isEmpty) return const SizedBox.shrink();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bekleyen Gönderilenler', style: serif(19)),
                  const SizedBox(height: 6),
                  for (final req in outgoing)
                    Card(
                      color: panel.withValues(alpha: 0.75),
                      child: ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.schedule,
                          size: 18,
                          color: muted,
                        ),
                        title: Text(
                          req.toName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Text(
                          'Onay bekliyor',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
              );
            },
          ),
          Text('Arkadaşlarım', style: serif(22)),
          const SizedBox(height: 8),
          StreamBuilder<List<FriendProfile>>(
            stream: _friendsStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: gold),
                  ),
                );
              }

              final friends = snapshot.data ?? const <FriendProfile>[];
              if (friends.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: panel.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: muted.withValues(alpha: 0.18)),
                  ),
                  child: const Text(
                    'Henüz arkadaş listende kimse yok. Davet kodunu paylaşarak birlikte okuma çevreni kurabilirsin.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (final friend in friends)
                    Card(
                      color: panel,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: ink,
                          child: Text(
                            friend.name.characters.first.toUpperCase(),
                            style: const TextStyle(color: gold),
                          ),
                        ),
                        title: Text(
                          friend.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.person_remove_outlined,
                            color: muted,
                            size: 20,
                          ),
                          tooltip: 'Arkadaşlıktan çıkar',
                          onPressed: () => _confirmRemoveFriend(friend),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
