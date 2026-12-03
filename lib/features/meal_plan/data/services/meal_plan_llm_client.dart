import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

enum _Model {
  geminiFlashLite('gemini-3.5-flash-lite'),
  groqGptOss20b('openai/gpt-oss-20b', isGroq: true),
  geminiFlash('gemini-3.8-flash'),
  groqGptOss120b('openai/gpt-oss-120b', isGroq: true),
  gemini36Flash('gemini-3.6-flash');

  const _Model(this.id, {this.isGroq = false});

  final String id;
  final bool isGroq;
}

class MealPlanLlmClient {
  MealPlanLlmClient._();

  static final shared = MealPlanLlmClient._();
  static const _timeout = Duration(seconds: 30);

  int _nextModelIndex = 0;

  Future<T> generate<T>({
    required String geminiApiKey,
    required String groqApiKey,
    required String prompt,
    required int maxOutputTokens,
    bool jsonOutput = false,
    required T Function(String) parse,
  }) async {
    final geminiKey = geminiApiKey.trim();
    final groqKey = groqApiKey.trim();
    final models = _Model.values;
    final attempts = <_Model>[];

    for (var offset = 0; offset < models.length; offset++) {
      final index = (_nextModelIndex + offset) % models.length;
      final model = models[index];
      if ((model.isGroq ? groqKey : geminiKey).isNotEmpty) {
        attempts.add(model);
      }
    }

    if (attempts.isEmpty) {
      throw StateError('Set GEMINI_API_KEY or GROQ_API_KEY to generate meals.');
    }

    // Reserve the next starting model before any HTTP call can yield.
    _nextModelIndex = (attempts.first.index + 1) % models.length;

    final failures = <String>[];
    for (final model in attempts) {
      try {
        final output = await _request(
          model: model,
          apiKey: model.isGroq ? groqKey : geminiKey,
          prompt: prompt,
          maxOutputTokens: maxOutputTokens,
          jsonOutput: jsonOutput,
        );
        return parse(output);
      } on TimeoutException {
        failures.add('${model.id} timed out');
      } on http.ClientException {
        failures.add('${model.id} had a network error');
      } on FormatException {
        failures.add('${model.id} returned invalid output');
      } on Exception catch (error) {
        failures.add('${model.id}: $error');
      }
    }

    throw Exception('All configured models failed. ${failures.join('; ')}.');
  }

  Future<String> _request({
    required _Model model,
    required String apiKey,
    required String prompt,
    required int maxOutputTokens,
    required bool jsonOutput,
  }) async {
    final uri = model.isGroq
        ? Uri.https('api.groq.com', '/openai/v1/chat/completions')
        : Uri.https(
            'generativelanguage.googleapis.com',
            '/v1beta/models/${model.id}:generateContent',
          );

    final body = model.isGroq
        ? {
            'model': model.id,
            'messages': [
              {'role': 'user', 'content': prompt},
            ],
            'reasoning_effort': 'low',
            'max_completion_tokens': maxOutputTokens,
            if (jsonOutput) 'response_format': {'type': 'json_object'},
          }
        : {
            'contents': [
              {
                'parts': [
                  {'text': prompt},
                ],
              },
            ],
            'generationConfig': {
              'thinkingConfig': {'thinkingLevel': 'LOW'},
              'maxOutputTokens': maxOutputTokens,
              if (jsonOutput) 'responseMimeType': 'application/json',
            },
          };

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            if (model.isGroq)
              'Authorization': 'Bearer $apiKey'
            else
              'x-goog-api-key': apiKey,
          },
          body: jsonEncode(body),
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final text =
        (model.isGroq ? _groqText(decoded) : _geminiText(decoded)).trim();
    if (text.isEmpty) {
      throw const FormatException('Empty response text');
    }
    return text;
  }

  String _groqText(Object? body) {
    if (body
        case {
          'choices': [
            {'finish_reason': 'stop', 'message': {'content': String text}},
            ...,
          ],
        }) {
      return text;
    }
    throw const FormatException('Missing or incomplete Groq response');
  }

  String _geminiText(Object? body) {
    if (body
        case {
          'candidates': [
            {'finishReason': 'STOP', 'content': {'parts': List parts}},
            ...,
          ],
        }) {
      return [
        for (final part in parts)
          if (part case {'text': String text} when part['thought'] != true)
            text,
      ].join();
    }
    throw const FormatException('Missing or incomplete Gemini response');
  }
}
