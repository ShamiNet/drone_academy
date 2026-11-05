import 'package:flutter/material.dart';
import 'ai_rich_response.dart';

class AiSummaryWidget extends StatelessWidget {
  const AiSummaryWidget({super.key, required this.summary});
  final String summary;
  @override
  Widget build(BuildContext context) => AiRichResponse(summary);
}
