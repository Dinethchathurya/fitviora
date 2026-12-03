import 'dart:convert';

import '../../domain/entities/ai_meal_recommendation.dart';
import 'meal_plan_llm_client.dart';

class GeminiMealService {
  const GeminiMealService({required this.apiKey, this.groqApiKey = ''});

  final String apiKey;
  final String groqApiKey;

  Future<List<AiMealRecommendation>> generateMeals(String prompt) {
    return MealPlanLlmClient.shared.generate(
      geminiApiKey: apiKey,
      groqApiKey: groqApiKey,
      prompt: prompt,
      maxOutputTokens: 9000,
      jsonOutput: true,
      parse: _parseMeals,
    );
  }

  List<AiMealRecommendation> _parseMeals(String responseText) {
    final decoded = jsonDecode(_removeMarkdownCodeBlock(responseText));
    if (decoded is! Map<String, dynamic> || decoded['meals'] is! List) {
      throw const FormatException('Expected a meals array');
    }

    // The view model resolves baseFoodId against the food component dataset.
    final recommendations = <AiMealRecommendation>[];
    final meals = decoded['meals'] as List;
    for (final rawMeal in meals.take(5)) {
      if (rawMeal is! Map<String, dynamic>) {
        continue;
      }

      try {
        recommendations.add(AiMealRecommendation.fromJson(rawMeal));
      } catch (_) {
        // Keep any valid recommendations from the same response.
        continue;
      }
    }

    if (recommendations.isEmpty) {
      throw const FormatException('No valid meal recommendations');
    }
    return recommendations;
  }

  String _removeMarkdownCodeBlock(String value) {
    var cleaned = value.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(
        RegExp(r'^```(?:json)?\s*', caseSensitive: false),
        '',
      );
      cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
    }
    return cleaned.trim();
  }
}
