class AiConfig {
  const AiConfig._();

  static const baseUrl = String.fromEnvironment('AI_BACKEND_BASE_URL');

  static bool get isConfigured => baseUrl.isNotEmpty;
}

