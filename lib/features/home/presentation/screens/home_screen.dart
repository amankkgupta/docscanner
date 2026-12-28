import 'package:docscan/features/camera/presentation/screens/camera_screen.dart';
import 'package:docscan/features/camera/presentation/viewmodels/scanner_viewmodels.dart';
import 'package:docscan/features/home/presentation/widgets/session_card.dart';
import 'package:docscan/features/session_detail/presentation/screens/session_detail_screen.dart';
import 'package:docscan/shared/widgets/empty_state_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onScan});

  final VoidCallback onScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionsProvider);
    return Scaffold(
      body: sessionsAsync.when(
        data: (sessions) {
          if (sessions.isEmpty) {
            return EmptyStateView(
              title: 'No scans yet',
              subtitle: 'Capture a document to start your first scan.',
              icon: Icons.description_outlined,
              action: FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Scan document'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.read(sessionsProvider.notifier).refresh(),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: sessions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final session = sessions[index];
                return SessionCard(
                  key: ValueKey(session.id),
                  session: session,
                  onOpen: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          session.isDraft && session.pages.isNotEmpty
                          ? CameraScreen(
                              standalone: true,
                              sessionId: session.id,
                            )
                          : SessionDetailScreen(sessionId: session.id),
                    ),
                  ),
                );
              },
            ),
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading scans'),
        ),
        error: (_, _) => EmptyStateView(
          title: 'Could not open your scans',
          subtitle: 'Check available storage and try again.',
          icon: Icons.error_outline,
          action: FilledButton(
            onPressed: () => ref.invalidate(sessionsProvider),
            child: const Text('Retry'),
          ),
        ),
      ),
    );
  }
}
