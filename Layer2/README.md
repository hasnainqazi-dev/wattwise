# Layer2 data, models, and runtime files

Layer 2 stores the UK inputs and outputs used by the training notebook and API.

```text
Layer2/
  dataset/uk/raw/
    daily_dataset.csv
    informations_households.csv
    uk_bank_holidays.csv
  dataset/uk/clean_daily.csv
  models/wattwise_model.joblib
  results/uk/
    forecast_results.csv
    forecast_test_predictions.csv
    monthly_classification_test.csv
    usage_cluster_profiles.csv
    training_summary.json
  tariff/example_tariff.csv
  database/wattwise.db (created by app.py)
```

The saved joblib bundle contains the Linear Regression model, the Logistic Regression pipeline and its training median cutoff, plus the K-means model, feature scaler, cluster labels, profiles, and the regression unusual-use threshold. `app.py` loads this bundle at startup. If it reports that the model bundle is outdated, run every cell in `Layer3/UK_Training_Test.ipynb` to regenerate it.

The notebook reads three UK raw CSV files and writes the cleaned daily table, all three model objects, held-out evaluation results, and cluster summaries. The supervised training period ends on 30 September 2013; the later UK holdout begins 1 October 2013. The K-means groups are fitted on household profiles from the training period.

The API reads the cleaned UK table to seed a demo household, reads the separate example tariff, and creates/uses the SQLite database for app-entered households, readings, and appliances. Pakistan data and half-hourly block files are not used by this project.
