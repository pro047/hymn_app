import 'package:flutter/material.dart';
import 'data/api_client.dart';
import 'data/team_storage.dart';
import 'data/token_storage.dart';
import 'screens/auth_gate.dart';
import 'screens/root_screen.dart';
import 'theme/app_theme.dart';

class HymnApp extends StatelessWidget {
  const HymnApp({
    super.key,
    this.tokenStorage,
    this.apiClient,
    this.prefetch,
    this.teamStorage,
  });

  final TokenStorage? tokenStorage;
  final TeamStorage? teamStorage;
  final ApiClient? apiClient;
  final ScorePrefetcher? prefetch;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Hymn',
      theme: AppTheme.light(),
      home: AuthGate(
        tokenStorage: tokenStorage,
        apiClient: apiClient,
        prefetch: prefetch,
        teamStorage: teamStorage,
      ),
    );
  }
}
