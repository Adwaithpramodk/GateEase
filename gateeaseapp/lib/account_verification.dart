import 'package:flutter/material.dart';
import 'package:gateeaseapp/api_config.dart';
import 'package:gateeaseapp/theme/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

class AccountVerificationPage extends StatelessWidget {
  const AccountVerificationPage({super.key, required this.rejected});

  final bool rejected;

  Future<void> _openHelp(BuildContext context) async {
    final site = Uri.parse(baseurl);
    final url = site.resolve(
      rejected ? '/StudentVerificationRejected' : '/StudentVerificationPending',
    );
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the native status and navigation available if no browser opens.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open GateEase help.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Account verification')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CircleAvatar(
                radius: 27,
                backgroundColor: rejected
                    ? AppTheme.errorLight
                    : AppTheme.warningLight,
                child: Icon(
                  rejected ? Icons.block_outlined : Icons.hourglass_top_rounded,
                  color: rejected ? AppTheme.error : AppTheme.primaryDark,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              rejected
                  ? 'Verification was declined'
                  : 'Waiting for verification',
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              rejected
                  ? 'Contact your college administrator for help with your GateEase account.'
                  : 'Your registration was received. You can sign in after a mentor or administrator verifies your account.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to sign in'),
            ),
            TextButton(
              onPressed: () => _openHelp(context),
              child: const Text('View contact details'),
            ),
          ],
        ),
      ),
    );
  }
}
