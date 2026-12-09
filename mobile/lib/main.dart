import 'dart:async';

import 'package:cloudcli_mobile/app.dart';
import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/secure_store.dart';
import 'package:cloudcli_mobile/state/auth_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = await SecureStore.create();
  final api = ApiClient();
  final auth = AuthController(api, store);

  runApp(
    MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        Provider<SecureStore>.value(value: store),
        ChangeNotifierProvider<AuthController>.value(value: auth),
      ],
      child: const CloudCliApp(),
    ),
  );

  unawaited(auth.bootstrap());
}
