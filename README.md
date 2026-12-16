# WattWise

WattWise is a UK household electricity project with three machine-learning tasks and a local Flutter app. The Python workflow prepares London Smart Meters daily data and builds the models. The Flask API loads those saved models and returns forecasts, monthly categories, usage groups, and example bill calculations.

## The three model tasks

1. **Linear Regression** predicts next_day household use in kWh from recent daily use and calendar features. The app can repeat this daily prediction to estimate the remaining month; this is not a separately trained monthly regression model.
2. **Logistic Regression** uses the first seven days of a month to classify whether that month's final total is likely to be above the median monthly use in the training period. The training-only cutoff is about 232.10 kWh.
3. **K-means** groups household usage patterns using average daily use, day-to-day variation, and the weekend-to-weekday use ratio. The group names are assigned after clustering: Balanced, Weekend-heavy, and Higher-use.

All three tasks use UK data. The chronological supervised holdout starts on 1 October 2013. It contains later dates for the selected homes, not completely unseen homes. K-means is fitted to household summaries from the training period.

## Project structure

```text
WattWise_Final/
  Layer1/                         Flutter interface
  Layer2/
    dataset/uk/raw/               Required UK source CSVs
    dataset/uk/clean_daily.csv    Cleaned UK daily readings
    models/wattwise_model.joblib  Saved regression, classifier, clusterer and scalers
    results/uk/                   Metrics, predictions, cluster profiles and summary
    tariff/example_tariff.csv     Example bill tariff, separate from ML
    database/                     Created by app.py for app data
  Layer3/
    UK_Training_Test.ipynb        UK data preparation and all three model tasks
    app.py                        Flask API and runtime calculations
  Documentation/                  Proposal, report, slides and code guide
  requirements.txt
```

## UK data and training

The notebook requires `daily_dataset.csv`, `informations_households.csv`, and `uk_bank_holidays.csv` in `Layer2/dataset/uk/raw/`. It selects 300 standard-tariff homes with at least 99% valid daily records from 1 July 2012 through 31 January 2014. Missing daily values are interpolated within each home.

From the project root, create and activate an environment, then install dependencies:

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate
# macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
```

Open `Layer3/UK_Training_Test.ipynb` in Jupyter and run all cells. It trains and evaluates the daily regressor and monthly classifier, fits K-means using training-period household profiles, and saves the model bundle and result files under Layer2. Rerun the notebook when you want to regenerate these outputs.

## Evaluation summary

| Task | UK result |
|---|---|
| Linear Regression, held-out next-day use | MAE 1.998 kWh, RMSE 3.857 kWh, R? 0.833 |
| Yesterday baseline, same test rows | MAE 2.290 kWh, RMSE 4.075 kWh, R? 0.813 |
| Logistic Regression, above-median month category | Accuracy 95.2%, precision 96.1%, recall 95.2%, F1 95.6% on 1,200 household-months |
| Logistic majority-category baseline | Accuracy 44.3% |
| K-means, three usage groups | Silhouette score 0.392 on training-period household profiles |

The monthly-classification threshold is set from the training months only. It uses first-week kWh and the month-of-year season features. The app displays this category after it has complete readings for days 1?7 of the current month. K-means uses training-period household profiles; the app assigns a pattern when it has 28 consecutive daily readings. Cluster names describe measured patterns and are not official household labels.

These scores describe this dataset and date split. They do not establish performance for another country or for unseen households. The next-day regression test is not a month-end forecast evaluation. Example tariff calculations are separate from all three models.

## Run the app

After training, start the API from the project root:

```bash
python Layer3/app.py
```

In a second terminal, start the Flutter web app:

```bash
cd Layer1
flutter pub get
flutter run -d chrome
```

The API creates `Layer2/database/wattwise.db` on startup and seeds a UK demo household if that database has no households. It loads the saved model bundle; it does not retrain on startup.
