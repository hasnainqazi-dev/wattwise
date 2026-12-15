"""Streamlit interface for the WattWise UK-trained models."""

from __future__ import annotations

import sys
from datetime import date
from pathlib import Path

import pandas as pd
import streamlit as st

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "Layer3"))

from app import Predictor  # noqa: E402


st.set_page_config(page_title="WattWise", layout="wide")


@st.cache_resource
def load_predictor() -> Predictor:
    return Predictor()


def daily_inputs(prefix: str, labels: list[str]) -> list[float]:
    values: list[float] = []
    for start in range(0, len(labels), 4):
        columns = st.columns(min(4, len(labels) - start))
        for column, label in zip(columns, labels[start : start + 4]):
            with column:
                values.append(
                    st.number_input(
                        label,
                        min_value=0.0,
                        value=0.0,
                        step=0.5,
                        key=f"{prefix}_{start}_{label}",
                    )
                )
    return values


st.title("WattWise")
st.caption("Household electricity forecasts and usage insights")

try:
    predictor = load_predictor()
except (FileNotFoundError, KeyError, RuntimeError, OSError) as error:
    st.error(f"WattWise could not load its trained model: {error}")
    st.info("Make sure Layer2/models/wattwise_model.joblib and Layer2/tariff/example_tariff.csv are in the repository.")
    st.stop()

forecast_tab, bill_tab, category_tab, pattern_tab = st.tabs(
    ["Forecast", "Bill estimate", "Monthly category", "Usage pattern"]
)

with forecast_tab:
    st.subheader("Estimate this month's electricity use")
    st.write("Enter the latest seven daily readings and the units already used this month.")
    forecast_date = st.date_input("Date of the latest reading", value=date.today(), key="forecast_date")
    labels = [f"Day {day} ago (kWh)" for day in range(7, 0, -1)]
    recent_values = daily_inputs("forecast", labels)
    units_so_far = st.number_input(
        "Units used so far this month (kWh)", min_value=0.0, value=0.0, step=1.0
    )

    if st.button("Forecast month end", type="primary"):
        days_left = pd.Period(forecast_date, freq="M").days_in_month - forecast_date.day
        future = predictor.forecast(
            recent_values,
            pd.date_range(pd.Timestamp(forecast_date) + pd.Timedelta(days=1), periods=days_left),
        )
        projected_units = units_so_far + float(future.sum())
        bill = predictor.tariff.bill(projected_units)
        first, second, third = st.columns(3)
        first.metric("Projected month total", f"{projected_units:.1f} kWh")
        second.metric("Estimated bill", f"{bill['total']:.2f}")
        third.metric("Tariff slab", str(bill["slab"]))
        st.caption("The forecast uses a model trained on UK household data. The example tariff is configured separately.")
        if not future.empty:
            st.line_chart(future.rename("Forecast kWh"))

with bill_tab:
    st.subheader("Estimate a bill from monthly units")
    monthly_units = st.number_input("Monthly electricity use (kWh)", min_value=0.0, value=200.0, step=5.0)
    if st.button("Calculate bill"):
        bill = predictor.tariff.bill(monthly_units)
        st.metric("Estimated total", f"{bill['total']:.2f}")
        st.write(f"Energy charge: {bill['energy_charge']:.2f}")
        st.write(f"Fixed charge: {bill['fixed_charge']:.2f}")
        st.write(f"Tax: {bill['tax']:.2f}")
        st.dataframe(pd.DataFrame(bill["slabs"]), hide_index=True, use_container_width=True)
        st.caption("Amounts use the example tariff included with WattWise.")

with category_tab:
    st.subheader("Classify a month's usage")
    month = st.date_input("Choose a date in the month", value=date.today(), key="category_month")
    st.write("Enter the first seven daily readings for that month.")
    first_week = daily_inputs("category", [f"Day {day} (kWh)" for day in range(1, 8)])
    if st.button("Classify month"):
        first_day = pd.Timestamp(month.year, month.month, 1)
        readings = pd.Series(first_week, index=pd.date_range(first_day, periods=7))
        result = predictor.classify_month(readings)
        left, right = st.columns(2)
        left.metric("Predicted category", result["label"])
        right.metric("Probability of above-median use", f"{result['probability_high']:.0%}")
        st.caption(f"Training median: {result['training_median_kwh']:.2f} kWh. This classifier was trained on UK data.")

with pattern_tab:
    st.subheader("Identify a usage pattern")
    upload = st.file_uploader("Upload a CSV with date and kwh columns", type="csv")
    st.caption("Provide at least 28 consecutive daily readings. The expected columns are date and kwh.")
    if upload is not None:
        try:
            table = pd.read_csv(upload)
            if not {"date", "kwh"}.issubset(table.columns):
                st.error("The CSV needs columns named date and kwh.")
            else:
                table["date"] = pd.to_datetime(table["date"], errors="raise")
                table["kwh"] = pd.to_numeric(table["kwh"], errors="raise")
                if table["date"].duplicated().any() or (table["kwh"] < 0).any():
                    st.error("Dates must be unique and kwh values must be non-negative.")
                else:
                    readings = pd.Series(table["kwh"].to_numpy(), index=table["date"]).sort_index()
                    group = predictor.usage_group(readings)
                    if group is None:
                        st.warning("Add complete daily readings for at least 28 consecutive days.")
                    else:
                        st.metric("Usage pattern", group["label"])
                        st.write(f"Average daily use: {group['mean_daily_kwh']:.2f} kWh")
                        st.caption("Usage groups are learned from UK household data.")
        except (ValueError, TypeError) as error:
            st.error(f"Could not read this CSV: {error}")

st.divider()
st.caption("WattWise models are trained on UK London Smart Meters data. Results are estimates, not official bills.")
