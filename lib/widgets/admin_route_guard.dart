import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../utils/admin_access.dart';

class AdminRouteGuard extends StatefulWidget {
  const AdminRouteGuard({
    super.key,
    required this.builder,
    this.ownerOnly = false,
    this.verifier,
  });
  final WidgetBuilder builder;
  final bool ownerOnly;
  final Future<Map<String, dynamic>> Function()? verifier;
  @override
  State<AdminRouteGuard> createState() => _AdminRouteGuardState();
}

class _AdminRouteGuardState extends State<AdminRouteGuard> {
  late Future<Map<String, dynamic>> _verification;
  @override
  void initState() {
    super.initState();
    _verify();
  }

  void _verify() {
    _verification =
        widget.verifier?.call() ??
        AdminAccess.verify(ownerOnly: widget.ownerOnly);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _verification,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const ScrollAwareScaffold(
          child: Scaffold(body: Center(child: CircularProgressIndicator())),
        );
      }
      final user = snapshot.data;
      if (snapshot.hasError ||
          user == null ||
          !(widget.ownerOnly
              ? AdminAccess.isOwner(user)
              : AdminAccess.isAdmin(user))) {
        return ScrollAwareScaffold(
          child: Scaffold(
            appBar: AppBar(title: const Text('التحقق من الصلاحيات')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 44),
                    const SizedBox(height: 16),
                    Text(
                      snapshot.error?.toString() ??
                          'ليس لديك تصريح للدخول إلى هذه الأداة.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => setState(_verify),
                      child: const Text('إعادة التحقق'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      ApiService.currentUser = user;
      return widget.builder(context);
    },
  );
}
