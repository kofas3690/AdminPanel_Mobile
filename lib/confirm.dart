import 'package:material_ui/material_ui.dart';
import 'device_auth.dart';
import 'models.dart';
import 'safety.dart';
import 'ui.dart';

/// What one risky action needs the person to see and do before anything is sent.
class ConfirmSpec {
  final String title; // "Restart nginx.service?"
  final String action; // the button: "Restart"
  final List<String> impacts; // plain sentences: what happens, who is affected, whether it can be undone
  final bool destructive; // red button
  final bool typeToConfirm; // the hostname must be typed
  final String authReason; // shown by Android in the fingerprint prompt
  final bool Function(Capabilities)? needs; // the right this action needs, re-checked against the panel at the last moment
  const ConfirmSpec({
    required this.title, required this.action, this.impacts = const [], this.destructive = false,
    this.typeToConfirm = false, required this.authReason, this.needs,
  });
}

/// The one confirmation every guarded action uses: which server, what will happen, optionally the typed hostname, then the
/// phone's identity check (when switched on in Safety settings). Returns true only when everything passed; false means nothing
/// was sent and nothing should be.
Future<bool> confirmAction(BuildContext context, Guard guard, ConfirmSpec spec) async {
  final r = await showModalBottomSheet<bool>(
    context: context, isScrollControlled: true, showDragHandle: true, useSafeArea: true,
    builder: (_) => ConfirmBody(guard: guard, spec: spec),
  );
  return r == true;
}

class ConfirmBody extends StatefulWidget {
  final Guard guard;
  final ConfirmSpec spec;
  const ConfirmBody({super.key, required this.guard, required this.spec});
  @override
  State<ConfirmBody> createState() => _ConfirmBodyState();
}

class _ConfirmBodyState extends State<ConfirmBody> {
  final _typed = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _typedOk => !widget.spec.typeToConfirm || typedMatches(_typed.text, widget.guard.hostname);

  Future<void> _go() async {
    if (busy || !_typedOk) return;
    setState(() { busy = true; problem = null; });
    final g = widget.guard, s = widget.spec;
    String? stop;
    try {
      final r = await g.safety.authorise(s.authReason);
      if (!r.ok) {
        stop = r.result == AuthResult.cancelled ? 'Not confirmed. Nothing was sent.' : (r.message ?? 'Not confirmed. Nothing was sent.');
      } else if (s.needs != null) {
        final c = await g.fresh(); // null = the panel could not be asked; the panel itself still refuses what is not allowed
        if (c != null && !s.needs!(c)) stop = 'Your rights on this server changed. Nothing was sent.';
      }
    } catch (_) {
      stop = 'Could not confirm. Nothing was sent.';
    }
    if (!mounted) return;
    if (stop != null) {
      setState(() { busy = false; problem = stop; });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.guard, s = widget.spec;
    final col = s.destructive ? context.c.bad : context.c.brand;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Pill(g.serverName, context.c.brand),
          if (g.hostname.isNotEmpty && g.hostname != g.serverName) Flexible(child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(g.hostname, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.c.muted, fontSize: 12.5)),
          )),
        ]),
        const SizedBox(height: 12),
        Text(s.title, style: TextStyle(color: context.c.ink, fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final i in s.impacts) Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.circle, size: 7, color: col)),
            const SizedBox(width: 10),
            Expanded(child: Text(i, style: TextStyle(color: context.c.ink, fontSize: 14, height: 1.3))),
          ]),
        ),
        if (s.typeToConfirm) ...[
          const SizedBox(height: 14),
          Text('Type ${g.hostname} to confirm', style: TextStyle(color: context.c.muted, fontSize: 13)),
          const SizedBox(height: 6),
          TextField(onTapOutside: (_) => hideKeyboard(),
            controller: _typed, autocorrect: false, enableSuggestions: false, textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: g.hostname, border: const OutlineInputBorder()),
          ),
        ],
        if (g.safety.requireAuth) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            Icon(Icons.fingerprint_rounded, size: 20, color: context.c.muted),
            const SizedBox(width: 8),
            Expanded(child: Text('You will be asked for your fingerprint or screen lock.', style: TextStyle(color: context.c.muted, fontSize: 13))),
          ]),
        ),
        if (problem != null) Padding(padding: const EdgeInsets.only(top: 12), child: Notice(problem!)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(
            style: s.destructive ? FilledButton.styleFrom(backgroundColor: context.c.bad) : null,
            onPressed: busy || !_typedOk ? null : _go,
            child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(s.action),
          )),
        ]),
      ]),
    );
  }
}
