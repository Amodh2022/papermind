import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app/app.dart';
import 'app/dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  // LiteRT-LM runs both the language model and EmbeddingGemma. No Hugging
  // Face token: every model PaperMind offers is ungated.
  await FlutterEdgeAi.initialize(
    inferenceEngines: [const LiteRtLmEngine()],
    embeddingBackends: [const LiteRtEmbeddingBackend()],
  );
  final deps = await AppDependencies.create();
  final ready = await deps.restoreModels();
  runApp(PaperMindApp(deps: deps, modelsReady: ready));
}
