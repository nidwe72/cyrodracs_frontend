import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../core/form_controller.dart';

/// The test ID of a form's marker while it checks (widgetLibrary.md
/// WG10.5, `testing.md` T4.2): `form.<form>.checking`.
String checkingMarkerId(String formCode) => 'form.$formCode.checking';

/// The test ID of a form's marker when it is not checking: `form.<form>.checked.<n>`,
/// n = [FormController.checksDone], how many times checking has ended.
String checkedMarkerId(String formCode, int checksDone) => 'form.$formCode.checked.$checksDone';

/// The neutral "checking" marker of a form (widgetLibrary.md WG10.5,
/// phase WB5a): one semantics node whose test ID tells the state of the
/// form's controller: `form.<form>.checking` while it checks
/// ([FormController.checking]: a check, an evaluation, a load or a save
/// in flight, or the first evaluation not answered yet), else
/// `form.<form>.checked.<n>` with n = [FormController.checksDone]. The
/// test kit waits on it instead of on GraphQL operation names: after an
/// action it waits for a larger n, so a call that ended before the next
/// frame still counts, and so does one whose marker a closing menu hid
/// from the browser's semantics tree meanwhile.
///
/// Nothing a user sees or hears changes: the node has no label, no role
/// and no action, it is one pixel at the top left corner of the [Stack]
/// it is put in (a positioned child, so it never moves the form), and it
/// takes no taps. Each state is a new node (keyed by its ID): Flutter
/// sends no semantics update when only an identifier changes
/// (`testing.md` T10.4).
class CheckingMarker extends StatefulWidget {
  /// Creates the marker of [controller] for the form [formCode].
  const CheckingMarker({super.key, required this.controller, required this.formCode});

  /// The form controller whose checking state is shown.
  final FormController controller;
  /// The form's code, part of the marker's test ID.
  final String formCode;

  @override
  State<CheckingMarker> createState() => _CheckingMarkerState();
}

class _CheckingMarkerState extends State<CheckingMarker> {
  @override
  void initState() {
    super.initState();
    widget.controller.checkingSignal.addListener(_changed);
  }

  @override
  void didUpdateWidget(CheckingMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.checkingSignal.removeListener(_changed);
      widget.controller.checkingSignal.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.checkingSignal.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      // a change during a build or layout: drawn in the next frame
      SchedulerBinding.instance.addPostFrameCallback((_) => _changed());
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final id = c.checking ? checkingMarkerId(widget.formCode) : checkedMarkerId(widget.formCode, c.checksDone);
    return Positioned(
      left: 0,
      top: 0,
      width: 1,
      height: 1,
      child: Semantics(
        key: ValueKey(id),
        identifier: id,
        container: true,
        child: const SizedBox.expand(),
      ),
    );
  }
}
