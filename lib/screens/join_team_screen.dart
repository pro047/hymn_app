import 'package:flutter/material.dart';

import '../data/team_api.dart';
import '../models/team_summary.dart';
import '../widgets/labeled_text_field.dart';

sealed class JoinOutcome {
  const JoinOutcome();
}

class JoinedTeam extends JoinOutcome {
  const JoinedTeam(this.team);

  final TeamSummary team;
}

class AlreadyMember extends JoinOutcome {
  const AlreadyMember();
}

class JoinSessionEnded extends JoinOutcome {
  const JoinSessionEnded();
}

class JoinTeamForm extends StatefulWidget {
  const JoinTeamForm({
    super.key,
    required this.teamApi,
    required this.onJoined,
    required this.onAlreadyMember,
    required this.onUnauthorized,
  });

  static const Key codeFieldKey = Key('join-code');
  static const Key submitButtonKey = Key('join-submit');
  static const Key errorTextKey = Key('join-error');

  final TeamApi teamApi;
  final ValueChanged<TeamSummary> onJoined;
  final VoidCallback onAlreadyMember;
  final VoidCallback onUnauthorized;

  @override
  State<JoinTeamForm> createState() => _JoinTeamFormState();
}

class _JoinTeamFormState extends State<JoinTeamForm> {
  final TextEditingController _controller = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final code = _controller.text;
    final invalid = validateJoinCode(code);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final team = await widget.teamApi.join(code);
      if (!mounted) return;
      setState(() => _submitting = false);
      widget.onJoined(team);
    } on JoinException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      if (e.sessionEnded) {
        widget.onUnauthorized();
      } else if (e.alreadyMember) {
        widget.onAlreadyMember();
      } else {
        setState(() => _error = e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledTextField(
          label: '초대 코드',
          fieldKey: JoinTeamForm.codeFieldKey,
          controller: _controller,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error,
            key: JoinTeamForm.errorTextKey,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: JoinTeamForm.submitButtonKey,
          onPressed: _submitting ? null : _submit,
          child: const Text('합류'),
        ),
      ],
    );
  }
}

class JoinTeamScreen extends StatelessWidget {
  const JoinTeamScreen({super.key, required this.teamApi});

  final TeamApi teamApi;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('코드로 팀 합류')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: JoinTeamForm(
            teamApi: teamApi,
            onJoined: (team) =>
                Navigator.of(context).pop<JoinOutcome>(JoinedTeam(team)),
            onAlreadyMember: () =>
                Navigator.of(context).pop<JoinOutcome>(const AlreadyMember()),
            // Pop first, or this screen stays on top of the login screen.
            onUnauthorized: () => Navigator.of(context)
                .pop<JoinOutcome>(const JoinSessionEnded()),
          ),
        ),
      ),
    );
  }
}
