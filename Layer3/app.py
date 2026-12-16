"""WattWise API and runtime helpers for regression, classification, and clusters.

Run from the repository root with ``python Layer3/app.py``. UK models are
trained in the ``UK_Training_Test.ipynb`` and saved to the ``Layer2/models``.
"""

from __future__ import annotations

import math
import json
import sqlite3
import sys
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from flask import Flask, abort, jsonify, request
from flask_cors import CORS

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "Layer2"
UK_DIR = DATA / "dataset" / "uk"
MODEL_FILE = DATA / "models" / "wattwise_model.joblib"
TARIFF_FILE = DATA / "tariff" / "example_tariff.csv"
DB_FILE = DATA / "database" / "wattwise.db"
FEATURES = ["lag_1", "lag_7", "rolling_mean_7", "is_holiday",
            "dow_tue", "dow_wed", "dow_thu", "dow_fri", "dow_sat", "dow_sun"]
DEMO_APPLIANCES = [("Refrigerator", 150, 8), ("LED lights", 60, 6), ("Television", 100, 4),
                   ("Laptop", 60, 5), ("Washing machine", 500, 0.5)]


class Tariff:
    """Simple progressive tarif loaded from the project's example tariff CSV."""

    def __init__(self, slabs, fixed_charge=0.0, tax_percent=0.0):
        self.slabs = slabs
        self.fixed_charge = fixed_charge
        self.tax_percent = tax_percent

    @classmethod
    def from_csv(cls, path=TARIFF_FILE):
        table = pd.read_csv(path)
        rows = table[table.item == "slab"].sort_values("slab_start")
        slabs = [(int(r.slab_start), None if pd.isna(r.slab_end) else int(r.slab_end), float(r.rate_per_unit))
                 for r in rows.itertuples()]
        value = lambda item: float(table.loc[table.item == item, "rate_per_unit"].iloc[0])
        return cls(slabs, value("fixed_charge"), value("tax_percent"))

    def slab_of(self, units):
        for number, (_, end, _) in enumerate(self.slabs, 1):
            if end is None or units <= end:
                return number

    def limit(self, number):
        end = self.slabs[number - 1][1]
        return math.inf if end is None else end

    def bill(self, units):
        if not math.isfinite(float(units)) or units < 0:
            raise ValueError("Units must be a non-negative number.")
        rows, remaining = [], float(units)
        for number, (start, end, rate) in enumerate(self.slabs, 1):
            used = min(remaining, math.inf if end is None else end - start + 1)
            if used <= 0:
                break
            rows.append({"slab": number, "units": round(used, 3), "rate": rate,
                         "amount": round(used * rate, 2)})
            remaining -= used
        energy = round(sum(row["amount"] for row in rows), 2)
        tax = round((energy + self.fixed_charge) * self.tax_percent / 100, 2)
        slab = self.slab_of(units)
        last = slab == len(self.slabs)
        return {"units": round(float(units), 3), "slab": slab, "slabs": rows,
                "energy_charge": energy, "fixed_charge": self.fixed_charge, "tax": tax,
                "total": round(energy + self.fixed_charge + tax, 2), "slab_rate": self.slabs[slab - 1][2],
                "units_to_next_slab": None if last else round(self.limit(slab) - units, 3),
                "next_slab_rate": None if last else self.slabs[slab][2]}


class Database:
    """Small SQLite store for household readings and appliance estimates."""

    def __init__(self, path):
        self.path = str(path)
        Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        with self.connect() as db:
            db.executescript("""
            CREATE TABLE IF NOT EXISTS households (id INTEGER PRIMARY KEY, name TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS readings (
              household_id INTEGER NOT NULL, date TEXT NOT NULL, kwh REAL NOT NULL CHECK(kwh >= 0),
              PRIMARY KEY(household_id, date));
            CREATE TABLE IF NOT EXISTS appliances (
              id INTEGER PRIMARY KEY, household_id INTEGER NOT NULL, name TEXT NOT NULL,
              watts REAL NOT NULL, hours_per_day REAL NOT NULL);
            """)

    def connect(self):
        db = sqlite3.connect(self.path)
        db.row_factory = sqlite3.Row
        return db

    def households(self):
        with self.connect() as db:
            return [dict(r) for r in db.execute("""SELECT h.id,h.name,COUNT(r.date) readings,MAX(r.date) last_date
              FROM households h LEFT JOIN readings r ON r.household_id=h.id GROUP BY h.id ORDER BY h.id""")]

    def household(self, home_id):
        with self.connect() as db:
            row = db.execute("SELECT * FROM households WHERE id=?", (home_id,)).fetchone()
        if row is None:
            return None
        return dict(row)

    def add_household(self, name):
        with self.connect() as db:
            cur = db.execute("INSERT INTO households(name) VALUES(?)", (name,))
            return {"id": cur.lastrowid, "name": name}

    def save_readings(self, home_id, readings):
        with self.connect() as db:
            db.executemany("INSERT OR REPLACE INTO readings VALUES(?,?,?)",
                           [(home_id, date, value) for date, value in readings])

    def readings(self, home_id):
        with self.connect() as db:
            rows = db.execute("SELECT date,kwh FROM readings WHERE household_id=? ORDER BY date", (home_id,)).fetchall()
        return pd.Series([r["kwh"] for r in rows], index=pd.DatetimeIndex([r["date"] for r in rows]), dtype=float)

    def delete_reading(self, home_id, date):
        with self.connect() as db:
            db.execute("DELETE FROM readings WHERE household_id=? AND date=?", (home_id, date))

    def appliances(self, home_id):
        with self.connect() as db:
            return [dict(r) for r in db.execute("SELECT * FROM appliances WHERE household_id=? ORDER BY id", (home_id,))]

    def add_appliance(self, home_id, name, watts, hours):
        with self.connect() as db:
            cur = db.execute("INSERT INTO appliances(household_id,name,watts,hours_per_day) VALUES(?,?,?,?)",
                             (home_id, name, watts, hours))
            return {"id": cur.lastrowid, "name": name, "watts": watts, "hours_per_day": hours}

    def delete_appliance(self, home_id, appliance_id):
        with self.connect() as db:
            db.execute("DELETE FROM appliances WHERE household_id=? AND id=?", (home_id, appliance_id))


def appliance_breakdown(appliances, tariff, days=30):
    rows = [{**a, "monthly_units": a["watts"] * a["hours_per_day"] * days / 1000} for a in appliances]
    total_units = sum(a["monthly_units"] for a in rows)
    bill = tariff.bill(total_units)
    for row in rows:
        share = row["monthly_units"] / total_units if total_units else 0
        row.update(monthly_units=round(row["monthly_units"], 2), share_percent=round(share * 100, 1),
                   cost=round(bill["total"] * share, 2))
    rows.sort(key=lambda a: a["monthly_units"], reverse=True)
    return {"appliances": rows, "total_units": round(total_units, 2), "slab": bill["slab"], "total_bill": bill["total"]}


class Predictor:
    def __init__(self):
        if not MODEL_FILE.exists():
            raise FileNotFoundError(f"Trained model not found at {MODEL_FILE}. Run Layer3/UK_Training_Test.ipynb first.")
        bundle = joblib.load(MODEL_FILE)
        required = {"regressor", "monthly_classifier", "monthly_high_cutoff_kwh",
                    "cluster_scaler", "cluster_model", "cluster_names", "cluster_profiles"}
        if required.difference(bundle):
            raise RuntimeError(
                "The saved model bundle is outdated. Run all cells in "
                "Layer3/UK_Training_Test.ipynb to generate the regression, classification, "
                "and clustering models."
            )
        self.model = bundle["regressor"]
        self.threshold = bundle["unusual_threshold"]
        self.monthly_classifier = bundle["monthly_classifier"]
        self.monthly_high_cutoff_kwh = float(bundle["monthly_high_cutoff_kwh"])
        self.cluster_scaler = bundle["cluster_scaler"]
        self.cluster_model = bundle["cluster_model"]
        self.cluster_names = {int(key): value for key, value in bundle["cluster_names"].items()}
        self.cluster_profiles = bundle["cluster_profiles"]
        self.tariff = Tariff.from_csv()

    def forecast(self, last_values, dates):
        history, result = list(last_values)[-7:], {}
        for day in dates:
            features = _feature_frame(history, day)
            value = max(0.0, float(self.model.predict(features)[0]))
            result[day] = value
            history.append(value)
            history = history[-7:]
        return pd.Series(result, dtype=float)

    def month_end(self, daily):
        last = daily.index.max()
        first = last.replace(day=1)
        required_start = min(first, last - pd.Timedelta(days=6))
        known = daily[daily.index >= required_start]
        missing = pd.date_range(known.index.min(), last).difference(known.index)
        if len(missing) or known.index.min() > first:
            raise ValueError(f"Readings are missing in {last:%B %Y}. Add a reading for each day from the 1st.")
        so_far = float(daily[daily.index >= first].sum())
        days_left = last.days_in_month - last.day
        if len(known) >= 7:
            future = self.forecast(known.values, pd.date_range(last + pd.Timedelta(days=1), periods=days_left))
            method = "UK-trained Linear Regression"
        else:
            future = pd.Series(so_far / last.day, index=pd.date_range(last + pd.Timedelta(days=1), periods=days_left))
            method = "average so far (short history)"
        return {"month": last.strftime("%Y-%m"), "last_reading": str(last.date()), "day": last.day,
                "days_in_month": last.days_in_month, "units_so_far": round(so_far, 2),
                "projected_total": round(so_far + float(future.sum()), 2), "method": method,
                "daily_forecast": [{"date": str(d.date()), "kwh": round(v, 2)} for d, v in future.items()]}

    def classify_month(self, daily):
        """Classify the month's final use after its first seven complete days."""
        if daily.empty:
            return None
        last = daily.index.max()
        first_seven = pd.date_range(last.replace(day=1), periods=7, freq="D")
        week = daily.reindex(first_seven)
        if week.isna().any():
            return None
        features = _month_classification_features(float(week.sum()), last.month)
        predicted_high = int(self.monthly_classifier.predict(features)[0])
        probability_high = float(self.monthly_classifier.predict_proba(features)[0, 1])
        return {
            "label": "Above training median" if predicted_high else "At or below training median",
            "predicted_high": bool(predicted_high),
            "probability_high": round(probability_high, 3),
            "training_median_kwh": round(self.monthly_high_cutoff_kwh, 2),
            "first_week_kwh": round(float(week.sum()), 2),
            "month": last.strftime("%Y-%m"),
        }

    def usage_group(self, daily):
        """Assign a household to a K-means usage pattern from 28 complete days."""
        if daily.empty:
            return None
        last = daily.index.max()
        dates = pd.date_range(last - pd.Timedelta(days=27), last, freq="D")
        recent = daily.reindex(dates)
        if recent.isna().any():
            return None
        features = _usage_cluster_features(recent)
        cluster_id = int(self.cluster_model.predict(self.cluster_scaler.transform(features))[0])
        return {
            "label": self.cluster_names[cluster_id],
            "mean_daily_kwh": round(float(features.iloc[0]["mean_daily_kwh"]), 2),
            "days_used": 28,
        }

    def slab_warning(self, month_end):
        bill = self.tariff.bill(month_end["projected_total"])
        return {"slab": bill["slab"], "projected_bill": bill["total"], "slab_rate": bill["slab_rate"],
                "units_to_next_slab": bill["units_to_next_slab"], "next_slab_rate": bill["next_slab_rate"]}

    def unusual_days(self, daily, last_n=30):
        found = []
        for day in daily.index[-last_n:]:
            history = daily[(daily.index >= day - pd.Timedelta(days=7)) & (daily.index < day)]
            if len(history) < 7:
                continue
            predicted = float(self.model.predict(_feature_frame(history.values, day))[0])
            if daily[day] - predicted > self.threshold:
                found.append({"date": str(day.date()), "actual_kwh": round(float(daily[day]), 2),
                              "predicted_kwh": round(predicted, 2)})
        return found


def _feature_frame(values, day):
    history = list(values)[-7:]
    row = {"lag_1": history[-1], "lag_7": history[0], "rolling_mean_7": np.mean(history),
           "is_holiday": 0, "dow_tue": 0, "dow_wed": 0, "dow_thu": 0,
           "dow_fri": 0, "dow_sat": 0, "dow_sun": 0}
    row.update({f"dow_{name}": int(day.day_of_week == i) for i, name in enumerate(
        ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]) if name != "mon"})
    return pd.DataFrame([row], columns=FEATURES)


def _month_classification_features(first_week_kwh, month_number):
    """Build the first-week and seasonal inputs used in notebook training."""
    angle = 2 * math.pi * int(month_number) / 12
    return pd.DataFrame([{
        "first_week_kwh": float(first_week_kwh),
        "month_sin": math.sin(angle),
        "month_cos": math.cos(angle),
    }], columns=["first_week_kwh", "month_sin", "month_cos"])


def _usage_cluster_features(daily):
    """Build the same use, variability, and weekend-ratio features as notebook training."""
    weekend = daily.index.day_of_week >= 5
    weekday_mean = float(daily[~weekend].mean())
    weekend_mean = float(daily[weekend].mean())
    return pd.DataFrame([{
        "mean_daily_kwh": float(daily.mean()),
        "daily_std_kwh": float(daily.std(ddof=1)),
        "weekend_weekday_ratio": weekend_mean / max(weekday_mean, 1e-9),
    }], columns=["mean_daily_kwh", "daily_std_kwh", "weekend_weekday_ratio"])


def monthly_summary(daily):
    months = [{"month": str(p), "units": round(float(v.sum()), 2), "complete": len(v) == p.days_in_month}
              for p, v in daily.groupby(daily.index.to_period("M"))]
    return {"months": months, "average_daily_kwh": round(float(daily.mean()), 2),
            "last_30_days": [{"date": str(d.date()), "kwh": round(float(v), 2)} for d, v in daily.iloc[-30:].items()]}


def saving_tips(slab, breakdown, unusual):
    tips = []
    if slab and slab["units_to_next_slab"] is not None and slab["units_to_next_slab"] <= 20:
        tips.append(f"You are {slab['units_to_next_slab']:.0f} units below the next slab.")
    if breakdown and breakdown["appliances"]:
        top = breakdown["appliances"][0]
        if top["share_percent"] >= 30:
            tips.append(f"{top['name']} uses {top['share_percent']:.0f}% of the appliance units; reduce its daily use if possible.")
    if unusual:
        tips.append(f"{len(unusual)} recent day(s) used much more than expected. Check for unusual appliance use.")
    return tips or ["Usage is steady and not close to a tariff slab limit."]


def add_demo_household(db):
    cleaned = UK_DIR / "clean_daily.csv"
    if not cleaned.exists():
        return
    uk = pd.read_csv(cleaned, parse_dates=["day"])
    home_id = str(uk["LCLid"].iloc[0])
    data = uk[uk["LCLid"] == home_id].tail(60)
    home = db.add_household(f"Demo: UK home ({home_id})")
    db.save_readings(home["id"], [(str(d.date()), float(k)) for d, k in zip(data.day, data.kwh)])
    for appliance in DEMO_APPLIANCES:
        db.add_appliance(home["id"], *appliance)


def build_report(model):
    """UK-only summaries for the 3 models consumed by the report page."""
    clean_file = UK_DIR / "clean_daily.csv"
    clean = pd.read_csv(clean_file, parse_dates=["day"]) if clean_file.exists() else pd.DataFrame()
    result_file = DATA / "results" / "uk" / "forecast_results.csv"
    summary_file = DATA / "results" / "uk" / "training_summary.json"
    rows = []
    if result_file.exists():
        table = pd.read_csv(result_file, index_col=0)
        rows = [[str(index)] + [None if pd.isna(v) else round(float(v), 3) for v in row]
                for index, row in table.iterrows()]
    summary = json.loads(summary_file.read_text(encoding="utf-8")) if summary_file.exists() else {}
    tariff = model.tariff
    return {"datasets": {"uk": {"name": "London Smart Meters (UK)", "role": "Training and held-out testing",
                                  "homes": int(clean.LCLid.nunique()) if len(clean) else 0,
                                  "rows": len(clean), "start": str(clean.day.min().date()) if len(clean) else "",
                                  "end": str(clean.day.max().date()) if len(clean) else ""}},
            "model": "Three models", "target": "Daily use, monthly category, and household usage patterns",
            "features": FEATURES, "results": {"columns": ["Evaluation", "MAE", "RMSE", "R2"], "rows": rows},
            "monthly_classification": summary.get("monthly_classification", {}),
            "usage_clusters": summary.get("usage_clusters", {}),
            "tariff": {"slabs": [{"from": start, "to": end, "rate": rate}
                                   for start, end, rate in tariff.slabs],
                       "fixed_charge": tariff.fixed_charge, "tax_percent": tariff.tax_percent},
            "scope": "All three models use UK London Smart Meters data. Regression and monthly classification are evaluated on later UK dates. K-means groups training-period household profiles. The test dates contain the selected households, not unseen homes."}


def create_app(db_file=DB_FILE):
    app = Flask(__name__)
    app.json.sort_keys = False
    CORS(app)
    db = Database(db_file)
    model = Predictor()
    report = build_report(model)
    if not db.households():
        add_demo_household(db)

    @app.errorhandler(ValueError)
    def bad_input(error):
        return jsonify({"error": str(error)}), 400

    @app.errorhandler(404)
    def not_found(error):
        return jsonify({"error": error.description}), 404

    def home_or_404(home_id):
        home = db.household(home_id)
        if home is None:
            abort(404, description=f"Household {home_id} was not found.")
        return home

    def number(body, key, low=0.0, high=None):
        value = body.get(key) if isinstance(body, dict) else None
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or value < low or (high is not None and value > high):
            raise ValueError(f"'{key}' must be a number from {low:g}" + (f" to {high:g}." if high else " up."))
        return float(value)

    @app.get("/health")
    def health():
        return jsonify({"status": "ok", "models": ["Linear Regression", "Logistic Regression", "K-means"],
                        "training_data": "UK only"})

    @app.get("/households")
    def households():
        return jsonify(db.households())

    @app.post("/households")
    def create_household():
        name = str((request.get_json(silent=True) or {}).get("name", "")).strip()
        if not name:
            raise ValueError("Please give the household a name.")
        return jsonify(db.add_household(name[:100])), 201

    @app.post("/households/<int:home_id>/readings")
    def add_readings(home_id):
        home_or_404(home_id)
        body = request.get_json(silent=True)
        rows = body if isinstance(body, list) else [body]
        parsed = []
        for row in rows:
            try:
                date = pd.Timestamp(row["date"]).normalize()
            except (TypeError, KeyError, ValueError):
                raise ValueError('Each reading needs a date like {"date":"2026-01-01","kwh":9.5}.') from None
            if date > pd.Timestamp.today().normalize():
                raise ValueError(f"{date.date()} is in the future.")
            parsed.append((str(date.date()), number(row, "kwh")))
        db.save_readings(home_id, parsed)
        return jsonify({"saved": len(parsed)})

    @app.get("/households/<int:home_id>/readings")
    def get_readings(home_id):
        home_or_404(home_id)
        return jsonify([{"date": str(d.date()), "kwh": round(float(v), 3)}
                        for d, v in db.readings(home_id).items()][::-1])

    @app.delete("/households/<int:home_id>/readings/<date>")
    def remove_reading(home_id, date):
        home_or_404(home_id)
        db.delete_reading(home_id, date)
        return jsonify({"deleted": date})

    @app.get("/households/<int:home_id>/dashboard")
    def dashboard(home_id):
        home = home_or_404(home_id)
        daily = db.readings(home_id)
        result = {"household": {"id": home["id"], "name": home["name"]}, "readings": len(daily)}
        if daily.empty:
            return jsonify(result)
        latest_month = daily[daily.index.to_period("M") == daily.index.max().to_period("M")]
        appliances = db.appliances(home_id)
        breakdown = appliance_breakdown(appliances, model.tariff) if appliances else None
        month_end = slab = None
        notes = []
        try:
            month_end = model.month_end(daily)
            slab = model.slab_warning(month_end)
        except ValueError as error:
            notes.append(str(error))
        unusual = model.unusual_days(daily)
        tips = saving_tips(slab, breakdown, unusual)
        return jsonify({**result, "bill_so_far": model.tariff.bill(float(latest_month.sum())), "month_end": month_end,
                        "monthly_classification": model.classify_month(daily),
                        "usage_group": model.usage_group(daily),
                        "slab": slab, "unusual_days": unusual,
                        "summary": monthly_summary(daily),
                        "this_month": [{"date": str(d.date()), "kwh": round(float(v), 3)} for d, v in latest_month.items()],
                        "tips": tips, "notes": notes})

    @app.get("/households/<int:home_id>/appliances")
    def get_appliances(home_id):
        home_or_404(home_id)
        items, daily = db.appliances(home_id), db.readings(home_id)
        return jsonify({"appliances": items, "breakdown": appliance_breakdown(items, model.tariff) if items else None,
                        "average_month_units": round(float(daily.mean()) * 30, 1) if len(daily) else None})

    @app.post("/households/<int:home_id>/appliances")
    def create_appliance(home_id):
        home_or_404(home_id)
        body = request.get_json(silent=True) or {}
        name = str(body.get("name", "")).strip()
        if not name:
            raise ValueError("Please give the appliance a name.")
        return jsonify(db.add_appliance(home_id, name[:100], number(body, "watts", low=1),
                                        number(body, "hours_per_day", high=24))), 201

    @app.delete("/households/<int:home_id>/appliances/<int:appliance_id>")
    def remove_appliance(home_id, appliance_id):
        home_or_404(home_id)
        db.delete_appliance(home_id, appliance_id)
        return jsonify({"deleted": appliance_id})

    @app.get("/project")
    def project():
        return jsonify(report)

    @app.post("/predict")
    def predict():
        body = request.get_json(silent=True) or {}
        values = body.get("last_7_days")
        if not isinstance(values, list) or len(values) != 7 or any(
                isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) or v < 0 for v in values):
            raise ValueError("'last_7_days' must contain 7 non-negative kWh values, oldest first.")
        try:
            date = pd.Timestamp(body.get("date")).normalize()
        except (TypeError, ValueError):
            raise ValueError("'date' must look like 2026-01-15.") from None
        so_far = number(body, "units_so_far")
        days_left = date.days_in_month - date.day
        future = model.forecast(values, pd.date_range(date + pd.Timedelta(days=1), periods=days_left))
        month_end = {"month": date.strftime("%Y-%m"), "day": date.day, "days_in_month": date.days_in_month,
                     "units_so_far": round(so_far, 2), "projected_total": round(so_far + float(future.sum()), 2),
                     "method": "UK-trained Linear Regression",
                     "daily_forecast": [{"date": str(d.date()), "kwh": round(v, 2)} for d, v in future.items()]}
        return jsonify({"month_end": month_end, "slab": model.slab_warning(month_end),
                        "bill": model.tariff.bill(month_end["projected_total"])})

    @app.post("/bill")
    def bill():
        return jsonify(model.tariff.bill(number(request.get_json(silent=True), "units")))

    return app


if __name__ == "__main__":
    create_app().run(host="0.0.0.0" if "--phone" in sys.argv else "127.0.0.1", port=5000)
