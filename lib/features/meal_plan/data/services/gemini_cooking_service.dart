import 'dart:convert';

import '../../domain/entities/ai_meal_recommendation.dart';
import 'meal_plan_llm_client.dart';

class GeminiCookingService {
  const GeminiCookingService({required this.apiKey, this.groqApiKey = ''});

  final String apiKey;
  final String groqApiKey;

  Future<String> generateCookingGuide({
    required AiMealRecommendation meal,
    required String mealType,
  }) {
    return MealPlanLlmClient.shared.generate(
      geminiApiKey: apiKey,
      groqApiKey: groqApiKey,
      prompt: _buildPrompt(meal: meal, mealType: mealType),
      maxOutputTokens: 2000,
      parse: (text) => text,
    );
  }

  String _buildPrompt({
    required AiMealRecommendation meal,
    required String mealType,
  }) {
    return jsonEncode({
      'task': 'Explain how to cook this Sri Lankan meal.',
      'rules': [
        'Return simple plain text only.',
        'Do not use markdown tables.',
        'Use clear step by step cooking instructions.',
        'Use only the provided meal details.',
        'Include ingredients, preparation steps, cooking steps, and serving advice.',
        'Keep it practical for a home cook in Sri Lanka.',
      ],
      'meal': {
        'mealType': mealType,
        'title': meal.title,
        'description': meal.description,
        'portionSize': meal.portionSize,
        'totalCalories': meal.totalCalories,
        'proteinG': meal.proteinG,
        'carbsG': meal.carbsG,
        'fatG': meal.fatG,
        'tags': meal.tags,
        'componentIds': meal.componentIds,
      },
    });
  }
}
