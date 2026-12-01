import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../controller.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/net_image.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = AppScope.of(context);
    final b = hc.branding;
    final c = context.hub;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (b.coatOfArms || b.ministryName.isNotEmpty) ...[
                          if (b.coatOfArms)
                            NetImage(b.coatPath, size: 88, auth: false, label: b.ministryName.isEmpty ? 'Coat of arms' : 'Coat of arms — ${b.ministryName}'),
                          if (b.ministryName.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              b.ministryName.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 1.3, color: c.text),
                            ),
                          ],
                          const SizedBox(height: 18),
                          Divider(color: c.border, height: 1),
                          const SizedBox(height: 20),
                        ],
                        const HubLogo(size: 52),
                        const SizedBox(height: 14),
                        Semantics(
                          header: true,
                          child: Text('Systems Hub', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: c.text)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sign in once to reach every service you have access to.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.muted, fontSize: 15),
                        ),
                        const SizedBox(height: 22),
                        if (hc.setupIssues.isNotEmpty) ...[
                          Semantics(
                            liveRegion: true,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: c.accent.withValues(alpha: .10),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: c.accent.withValues(alpha: .4)),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Icon(Icons.settings_outlined, size: 18, color: c.text),
                                  const SizedBox(width: 6),
                                  Text('Setup needed', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                                ]),
                                const SizedBox(height: 6),
                                Text('Sign-in is turned off until an administrator sets these in Coolify (Environment Variables), then redeploys:',
                                    style: TextStyle(color: c.text, fontSize: 14)),
                                const SizedBox(height: 6),
                                for (final issue in hc.setupIssues)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text('• $issue', style: TextStyle(color: c.text, fontSize: 14, fontFamily: 'monospace')),
                                  ),
                              ]),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (hc.loginError != null) ...[
                          Semantics(
                            liveRegion: true,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: c.danger.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                              child: Text(hc.loginError!, style: TextStyle(color: c.danger)),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: hc.signingIn || hc.setupIssues.isNotEmpty ? null : hc.signIn,
                            child: hc.signingIn
                                ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.onAccent))
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5)),
                                        child: ExcludeSemantics(child: SvgPicture.asset('assets/images/authentik.svg', width: 18, height: 18)),
                                      ),
                                      const SizedBox(width: 10),
                                      const Text('Sign in with Authentik'),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Single sign-on. What you see depends on your Authentik groups.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.muted, fontSize: 13),
                        ),
                        if (b.logo) ...[
                          const SizedBox(height: 18),
                          NetImage(b.logoPath, size: 44, auth: false, label: b.ministryName.isEmpty ? 'Ministry logo' : '${b.ministryName} logo'),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              top: 12,
              right: 12,
              child: Row(children: [A11yButton(), SizedBox(width: 6), ThemeToggle()]),
            ),
          ],
        ),
      ),
    );
  }
}
