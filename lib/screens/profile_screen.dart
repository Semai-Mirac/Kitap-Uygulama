import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../services/auth_service.dart';
import '../services/exceptions.dart';
import '../services/social_repo.dart';

class ProfileScreen extends StatefulWidget {
  final Future<void> Function()? onDeleteAccount;
  final Future<void> Function()? onSignOut;

  const ProfileScreen({
    super.key,
    this.onDeleteAccount,
    this.onSignOut,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _busy = false;
  String _inviteCode = '';

  @override
  void initState() {
    super.initState();
    final uid = Auth.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _inviteCode = SocialRepo.cachedInviteCodeFor(uid);
      SocialRepo.syncUserProfile().then((synced) {
        if (mounted && synced != _inviteCode) {
          setState(() => _inviteCode = synced);
        }
      }).catchError((_) {});
    }
  }

  Future<void> _handleSignOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await (widget.onSignOut ?? Auth.signOut)();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Çıkış yapılırken hata oluştu: $e')),
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _confirmAndDeleteAccount() async {
    if (_busy) return;

    var acknowledged = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: panel,
              title: Text('Hesabımı kalıcı olarak sil', style: serif(24)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bu işlem geri alınamaz. Silinecek verileriniz:',
                      style: TextStyle(
                        color: parchment,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '• Kütüphanenizdeki tüm kitaplar, puanlar ve kişisel notlar\n'
                      '• Kaydettiğiniz tüm kitap alıntıları\n'
                      '• Keşfet akışında paylaştığınız incelemeler\n'
                      '• Arkadaş bağlantılarınız, davet kodunuz ve profiliniz',
                      style: TextStyle(
                        color: muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Güvenliğiniz için oturumunuz eskiyse Google hesabınızla yeniden doğrulama istenebilir.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12.5,
                        height: 1.38,
                      ),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setDialogState(
                        () => acknowledged = !acknowledged,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: acknowledged,
                              activeColor: Colors.redAccent.shade200,
                              checkColor: ink,
                              visualDensity: VisualDensity.compact,
                              onChanged: (v) => setDialogState(
                                () => acknowledged = v ?? false,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text(
                                  'Tüm verilerimin kalıcı olarak silineceğini anladım ve onaylıyorum.',
                                  style: TextStyle(
                                    color: parchment,
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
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
                    disabledBackgroundColor:
                        Colors.redAccent.shade200.withValues(alpha: 0.35),
                    disabledForegroundColor: ink.withValues(alpha: 0.6),
                  ),
                  onPressed: acknowledged
                      ? () => Navigator.pop(dialogContext, true)
                      : null,
                  child: const Text('Hesabımı sil'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await (widget.onDeleteAccount ?? Auth.deleteAccount)();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Hesabınız ve tüm verileriniz kalıcı olarak silindi.'),
          ),
        );
    } on AccountDeletionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Hesap silinemedi: $e')),
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Auth.currentUser;
    final displayName =
        (user?.displayName ?? '').trim().isEmpty ? 'Okur' : user!.displayName!;
    final inviteCode = _inviteCode;

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Profil ve Ayarlar', style: serif(30)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: gold.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: ink,
                    child: Text(
                      displayName.characters.first.toUpperCase(),
                      style: serif(24).copyWith(color: gold),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: serif(24),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (inviteCode.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () async {
                              await Clipboard.setData(
                                ClipboardData(text: inviteCode),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: Text('Davet kodu kopyalandı.'),
                                  ),
                                );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Davet kodu: $inviteCode',
                                    style: const TextStyle(
                                      color: gold,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.copy_outlined,
                                  size: 14,
                                  color: gold,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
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
                  Text(
                    'Veri ve Gizlilik Özeti',
                    style: serif(20).copyWith(color: gold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• Kitap notlarınız, sayfa ilerlemeniz ve alıntılarınız varsayılan olarak yalnızca size özeldir.\n'
                    '• Yalnızca görünürlüğünü "Arkadaşlar" veya "Herkes" olarak seçtiğiniz kitap yorumları inceleme akışında paylaşılır.\n'
                    '• Arkadaş ekleme yalnızca davet koduyla çalışır; e-posta adresiniz diğer kullanıcılara gösterilmez.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 13,
                      height: 1.48,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: parchment,
                  side: BorderSide(color: muted.withValues(alpha: 0.35)),
                ),
                onPressed: _busy ? null : _handleSignOut,
                icon: const Icon(Icons.logout, size: 19, color: gold),
                label: const Text('Oturumu kapat'),
              ),
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: panel.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.redAccent.shade100.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hesap Yönetimi',
                    style: serif(20).copyWith(
                      color: Colors.redAccent.shade100,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Hesabınızı sildiğinizde tüm kitap kayıtlarınız, özel notlarınız, alıntılarınız, paylaşılan incelemeleriniz ve arkadaş bağlantılarınız geri döndürülemez biçimde kaldırılır.',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12.5,
                      height: 1.42,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent.shade100,
                        side: BorderSide(
                          color:
                              Colors.redAccent.shade100.withValues(alpha: 0.55),
                        ),
                      ),
                      onPressed: _busy ? null : _confirmAndDeleteAccount,
                      icon: _busy
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.redAccent.shade100,
                              ),
                            )
                          : const Icon(Icons.delete_forever_outlined, size: 20),
                      label: Text(
                        _busy ? 'Hesabınız siliniyor...' : 'Hesabımı sil',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
