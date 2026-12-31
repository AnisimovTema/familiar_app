import 'package:familiar/features/files/domain/demo_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'verified synthetic chunks pause/resume and complete exact full digest',
    (tester) async {
      final bloc = DemoTransferCubit(
        tickInterval: const Duration(milliseconds: 100),
      );
      addTearDown(bloc.close);
      bloc.start(DemoTransferDirection.upload);
      expect(bloc.state.verifiedBytes, 0);
      await tester.pump(const Duration(milliseconds: 200));
      expect(bloc.state.verifiedBytes, 2 * DemoTransferCubit.chunk);
      bloc.pause();
      final offset = bloc.state.verifiedBytes;
      await tester.pump(const Duration(seconds: 1));
      expect(bloc.state.phase, DemoTransferPhase.paused);
      expect(bloc.state.verifiedBytes, offset);
      bloc.start(
        DemoTransferDirection.download,
      ); // no replacement of paused state
      expect(bloc.state.direction, DemoTransferDirection.upload);
      bloc.resume();
      await tester.pump(const Duration(milliseconds: 600));
      expect(bloc.state.phase, DemoTransferPhase.complete);
      expect(bloc.state.verifiedBytes, DemoTransferCubit.total);
      expect(bloc.state.progress, 1);
    },
  );

  testWidgets(
    'cancel and close invalidate pending chunk work; no stale completion',
    (tester) async {
      final bloc = DemoTransferCubit(
        tickInterval: const Duration(milliseconds: 100),
      );
      bloc.start(DemoTransferDirection.download);
      await tester.pump(const Duration(milliseconds: 100));
      expect(bloc.state.verifiedBytes, DemoTransferCubit.chunk);
      bloc.cancel();
      await tester.pump(const Duration(seconds: 2));
      expect(bloc.state.phase, DemoTransferPhase.cancelled);
      expect(bloc.state.verifiedBytes, 0);
      bloc.resume();
      expect(bloc.state.phase, DemoTransferPhase.cancelled);
      bloc.start(DemoTransferDirection.upload);
      await tester.pump(const Duration(milliseconds: 100));
      expect(bloc.state.direction, DemoTransferDirection.upload);
      await bloc.close();
      await tester.pump(const Duration(seconds: 1));
      expect(bloc.isClosed, isTrue);
    },
  );
}
