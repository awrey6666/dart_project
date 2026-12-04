import 'package:flutter/material.dart';

import '../screens/study_shell.dart';
import '../theme/study_theme.dart';
import '../widgets/app_logo.dart';
import 'admin_page.dart';
import 'learn_scope.dart';

/// Եթե օգտատերը մուտք չի գործել՝ ցույց է տալիս մուտքի էջը։ Ադմինի տվյալներով
/// մուտքի դեպքում բացվում է ադմինի վահանակը, մնացածի համար՝ հիմնական հավելվածը։
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    if (learn.isAdmin) return const AdminPage(showLogout: true);
    return learn.signedIn ? const StudyShell() : const AuthPage();
  }
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool? _registerMode;
  var _busy = false;
  var _hidden = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final learn = LearnScope.of(context);
    final register = learn.registrationOpen && (_registerMode ?? false);
    final error = register
        ? await learn.register(_name.text, _password.text)
        : await learn.login(_name.text, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final learn = LearnScope.of(context);
    // Սկզբնական էկրանը միշտ մուտքն է (ադմինը այստեղից է մտնում վահանակ)։
    final register = learn.registrationOpen && (_registerMode ?? false);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 40,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: AppLogo(height: 68)),
                ),
                const SizedBox(height: 10),
                Text(
                  'Ուսուցում և գիտելիքների զարգացում՝ խաղի միջոցով',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                Text(
                  register ? 'Ստեղծել նոր հաշիվ' : 'Մուտք գործել',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Անուն',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: _hidden,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Գաղտնաբառ',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Ցույց տալ' : 'Թաքցնել',
                      icon: Icon(
                        _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, size: 20, color: scheme.onErrorContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(_error!, style: TextStyle(color: scheme.onErrorContainer)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : Text(register ? 'Ստեղծել հաշիվ' : 'Մուտք'),
                ),
                const SizedBox(height: 8),
                if (learn.registrationOpen)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _registerMode = !register;
                            _error = null;
                          }),
                    child: Text(
                      register ? 'Արդեն ունե՞ք հաշիվ։ Մուտք' : 'Նոր օգտատեր։ Ստեղծել հաշիվ',
                    ),
                  ),
                if (learn.adminOnlyLogin)
                  Text(
                    'Մուտքը թույլատրված է միայն ադմիններին։',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: studyHeroGradient(scheme)),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: wide
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Row(
                        children: [
                          const Expanded(child: _Welcome()),
                          const SizedBox(width: 48),
                          form,
                        ],
                      ),
                    )
                  : form,
            ),
          ),
        ),
      ),
    );
  }
}

/// Լայն էկրանի ձախ մասը՝ հավելվածի կարճ ներկայացում։
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const white = Colors.white;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleMedium?.copyWith(color: white.withValues(alpha: 0.95)),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Սովորիր ավելի խելացի', style: theme.textTheme.headlineMedium?.copyWith(color: white)),
        const SizedBox(height: 10),
        Text(
          'Պլանավորիր դասերը, հետևիր գնահատականներին և զարգացրու գիտելիքներդ մեկ վայրում։',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: white.withValues(alpha: 0.85),
            height: 1.4,
          ),
        ),
        const SizedBox(height: 28),
        point(Icons.calendar_month_outlined, 'Դասացուցակ և օրացույց'),
        point(Icons.assignment_turned_in_outlined, 'Տնային աշխատանքներ և քննություններ'),
        point(Icons.insights_outlined, 'Գնահատականներ և առաջընթաց'),
        point(Icons.rocket_launch_outlined, 'Ինտերակտիվ դասեր և վարժություններ'),
      ],
    );
  }
}
