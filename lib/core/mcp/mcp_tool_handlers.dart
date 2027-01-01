import '../storage/app_preferences.dart';
import 'mcp_models.dart';

abstract interface class McpTools {
  AppPreferences get preferences;
  Future<Object> call(String name, Json args);
  void dispose();
}
