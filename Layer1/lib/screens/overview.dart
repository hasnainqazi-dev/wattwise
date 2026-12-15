import 'package:flutter/material.dart';

import '../widgets.dart';

/// Results and explanations for the three UK-only machine-learning tasks.
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key, required this.project});

  final Map<String, dynamic> project;

  @override
  Widget build(BuildContext context) {
    final dataset = project['datasets']['uk'] as Map<String, dynamic>;
    final results = project['results'] as Map<String, dynamic>;
    final rows = results['rows'] as List;
    final test = rows.where((row) => row[0] == 'Linear Regression (UK test)').firstOrNull;
    final baseline = rows.where((row) => row[0] == 'Baseline: same as yesterday (UK test)').firstOrNull;
    final monthly = project['monthly_classification'] as Map<String, dynamic>;
    final classScores = monthly['scores'] as Map<String, dynamic>;
    final clusterInfo = project['usage_clusters'] as Map<String, dynamic>;
    final profiles = (clusterInfo['profiles'] as List).cast<Map<String, dynamic>>();

    return AppPage(
      title: 'UK model report',
      description: 'Three models answer three different questions using UK household electricity data.',
      children: [
        Columns(minWidth: 230, children: [
          Kpi(label: 'Training and test data', value: '${dataset['homes']} UK homes', caption: '${dataset['rows']} daily records'),
          const Kpi(label: 'Machine-learning methods', value: '3', caption: 'Regression ? classification ? clustering'),
          Kpi(label: 'Daily test MAE', value: test == null ? 'Run notebook' : '${d(test[1]).toStringAsFixed(2)} kWh',
              caption: baseline == null ? 'Held-out UK dates' : 'Yesterday baseline: ${d(baseline[1]).toStringAsFixed(2)} kWh'),
        ]),
        gap,
        AppCard(
          title: 'Three tasks in this project',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
            _Point('Predict daily use', 'Linear Regression estimates next-day kWh from recent use and calendar features.'),
            _Point('Classify a month', 'Logistic Regression uses the first seven days to estimate whether full-month use will exceed the UK training median.'),
            _Point('Describe usage patterns', 'K-means groups households using average use, daily variation, and weekend use.'),
            _Point('Evaluate in time order', 'The two supervised models train on earlier dates and are scored on later UK dates. The same selected homes appear in both periods.'),
          ]),
        ),
        const SizedBox(height: 20),
        AppCard(
          title: 'Linear Regression ? next-day kWh',
          subtitle: 'Lower MAE and RMSE mean smaller errors. R? summarizes model fit.',
          child: SimpleTable.results(results),
        ),
        const SizedBox(height: 20),
        AppCard(
          title: 'Logistic Regression ? monthly category',
          subtitle: 'After the first seven days, estimate whether the complete month will finish above the training-period median.',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Training cutoff: ${kwh(monthly['training_month_median_kwh'])} per month ? test examples: ${monthly['test_rows']} household-months'),
            const SizedBox(height: 12),
            SimpleTable(columns: const ['Test measure', 'Score'], numeric: false, rows: [
              ['Accuracy', '${(d(classScores['accuracy']) * 100).toStringAsFixed(1)}%'],
              ['Precision for above-median months', '${(d(classScores['precision_high']) * 100).toStringAsFixed(1)}%'],
              ['Recall for above-median months', '${(d(classScores['recall_high']) * 100).toStringAsFixed(1)}%'],
              ['F1 for above-median months', '${(d(classScores['f1_high']) * 100).toStringAsFixed(1)}%'],
              ['Training-majority baseline accuracy', '${(d(classScores['majority_baseline_accuracy']) * 100).toStringAsFixed(1)}%'],
            ]),
            const SizedBox(height: 10),
            const Text('Accuracy is the share of correct labels. Precision asks how often above-median predictions were right; recall asks how many truly above-median months were found. The scores describe later dates for selected UK homes.'),
          ]),
        ),
        const SizedBox(height: 20),
        AppCard(
          title: 'K-means ? household usage patterns',
          subtitle: 'Three groups fitted on training-period household summaries. Names describe the measured patterns.',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Silhouette score: ${d(clusterInfo['silhouette']).toStringAsFixed(3)} ? a summary of how separated the fitted groups are.'),
            const SizedBox(height: 12),
            SimpleTable(columns: const ['Pattern', 'Homes', 'Mean use', 'Daily variation', 'Weekend / weekday'], numeric: false, rows: [
              for (final profile in profiles)
                [
                  profile['usage_group'], profile['households'],
                  '${d(profile['mean_daily_kwh']).toStringAsFixed(1)} kWh/day',
                  '${d(profile['daily_std_kwh']).toStringAsFixed(1)} kWh',
                  '${d(profile['weekend_weekday_ratio']).toStringAsFixed(2)}?',
                ],
            ]),
            const SizedBox(height: 10),
            const Text('K-means does not learn correct answer labels. The group names are assigned after fitting to make the measured patterns easier to describe.'),
          ]),
        ),
        const SizedBox(height: 20),
        AppCard(
          title: 'Data and limitations',
          child: Text(
            '${dataset['name']} ? ${dataset['start']} to ${dataset['end']}\n\n'
            '${project['scope']} Month-end estimates recursively apply the daily model and have not been separately evaluated. '
            'The tariff used by the bill tools is a separate example tariff.',
            style: const TextStyle(color: AppColors.muted, height: 1.5),
          ),
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.title, this.text);
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check, size: 16, color: AppColors.brand)),
      const SizedBox(width: 10),
      Expanded(child: Text.rich(TextSpan(children: [
        TextSpan(text: '$title. ', style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: text),
      ]), style: const TextStyle(color: AppColors.text, height: 1.5))),
    ]),
  );
}
