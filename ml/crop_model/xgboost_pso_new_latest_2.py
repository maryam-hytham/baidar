"""
Crop Recommendation Model — Sohar / Al-Batinah Project
Algorithm: XGBoost optimized with Particle Swarm Optimization (PSO)

.
"""

import os
import time

import joblib
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import pyswarms as ps
import seaborn as sns
import xgboost as xgb
from sklearn.metrics import (
    accuracy_score, classification_report, confusion_matrix,
    f1_score, precision_score, recall_score,
)
from sklearn.model_selection import (
    StratifiedKFold, cross_val_score, train_test_split,
)
from sklearn.preprocessing import LabelEncoder

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
DATA_PATH = "oman_crop_dataset_final.csv"
FEATURES = ["N", "P", "K", "temperature", "humidity", "ph", "rainfall"]
LABEL_COL = "label"
RANDOM_STATE = 42
TEST_SIZE = 0.30

# PSO search space for XGBoost: [max_depth, learning_rate, n_estimators,
# min_child_weight, subsample]. These bounds and the swarm settings below
# (10 particles, 15 iterations, w=0.9, c1=0.5, c2=0.3) match the ones
# documented in the project write-up.
PARAM_NAMES = ["max_depth", "learning_rate", "n_estimators",
               "min_child_weight", "subsample"]
LOWER_BOUNDS = np.array([3, 0.01, 50, 1, 0.6])
UPPER_BOUNDS = np.array([12, 0.30, 400, 10, 1.0])
N_PARTICLES = 10
N_ITERS = 15
PSO_OPTIONS = {"c1": 0.5, "c2": 0.3, "w": 0.9}


# ---------------------------------------------------------------------------
# Step 1 — Load and inspect
# ---------------------------------------------------------------------------
def load_and_inspect(path):
    df = pd.read_csv(path)

    print("=" * 70)
    print("STEP 1 — LOAD AND INSPECT")
    print("=" * 70)
    print(f"Dataset shape: {df.shape[0]} rows, {df.shape[1]} columns\n")
    print("Data types:")
    print(df.dtypes, "\n")
    print("Crop class distribution:")
    print(df[LABEL_COL].value_counts(), "\n")
    print("Summary statistics:")
    print(df[FEATURES].describe().round(2))
    return df


# ---------------------------------------------------------------------------
# Step 2 — Clean
# ---------------------------------------------------------------------------
def clean_dataset(df):
    print("\n" + "=" * 70)
    print("STEP 2 — CLEAN")
    print("=" * 70)

    before = len(df)
    df = df.drop_duplicates()
    print(f"Duplicate rows removed: {before - len(df)} "
          f"({len(df)} rows remain)")

    invalid_ph = df[(df["ph"] < 0) | (df["ph"] > 14)]
    print(f"Invalid pH values (outside 0-14): {len(invalid_ph)}")

    for col in ["N", "P", "K", "rainfall", "humidity", "temperature"]:
        negative = df[df[col] < 0]
        print(f"Negative {col} values: {len(negative)}")

    invalid_humidity = df[df["humidity"] > 100]
    print(f"Humidity values above 100%: {len(invalid_humidity)}")

    zero_n = df[df["N"] == 0]
    print(f"Rows with N = 0 (kept — nutrient-deficient soil is real "
          f"data, not invalid data): {len(zero_n)}")

    return df


# ---------------------------------------------------------------------------
# Step 3 — Handle missing values (generalized: works on any numeric dataset)
# ---------------------------------------------------------------------------
def handle_missing_values(df):
    print("\n" + "=" * 70)
    print("STEP 3 — MISSING VALUES")
    print("=" * 70)

    numeric_cols = df.select_dtypes(include="number").columns
    print("Missing values per numeric column (before imputation):")
    print(df[numeric_cols].isnull().sum())

    for col in numeric_cols:
        missing_count = df[col].isnull().sum()
        if missing_count > 0:
            col_mean = df[col].mean()
            df[col] = df[col].fillna(col_mean)
            print(f"Filled {missing_count} missing values in "
                  f"'{col}' with mean = {col_mean:.2f}")

    print(f"Final shape after cleaning: {df.shape}")
    return df


# ---------------------------------------------------------------------------
# Step 4 — Train/test split (70/30, stratified) + label encoding
# ---------------------------------------------------------------------------
def split_dataset(df):
    print("\n" + "=" * 70)
    print("STEP 4 — TRAIN/TEST SPLIT (70% / 30%) + LABEL ENCODING")
    print("=" * 70)

    X = df[FEATURES]
    y_raw = df[LABEL_COL]

    # XGBoost's sklearn API requires integer class labels, not strings.
    label_encoder = LabelEncoder()
    y = label_encoder.fit_transform(y_raw)

    print("Label encoding (crop name -> integer):")
    for i, crop in enumerate(label_encoder.classes_):
        print(f"  {i}: {crop}")

    X_train, X_test, y_train, y_test = train_test_split(
        X, y,
        test_size=TEST_SIZE,
        random_state=RANDOM_STATE,
        shuffle=True,
        stratify=y,
    )

    print(f"\nTraining set: {X_train.shape[0]} rows")
    print(f"Testing set:  {X_test.shape[0]} rows")
    print("\nTraining set class distribution:")
    print(pd.Series(y_train).value_counts())
    print("\nTesting set class distribution:")
    print(pd.Series(y_test).value_counts())

    return X_train, X_test, y_train, y_test, label_encoder


# ---------------------------------------------------------------------------
# Step 5 — Baseline model (default hyperparameters)
# ---------------------------------------------------------------------------
def train_baseline(X_train, y_train, X_test, y_test, label_encoder, n_classes):
    print("\n" + "=" * 70)
    print("STEP 5 — BASELINE XGBOOST (default hyperparameters)")
    print("=" * 70)

    model = xgb.XGBClassifier(
        objective="multi:softprob",
        num_class=n_classes,
        eval_metric="mlogloss",
        random_state=RANDOM_STATE,
    )
    model.fit(X_train, y_train)

    metrics = evaluate_model(model, X_test, y_test, label_encoder, "Baseline")
    return model, metrics


# ---------------------------------------------------------------------------
# Step 6 — PSO hyperparameter search
# ---------------------------------------------------------------------------
def run_pso(X_train, y_train, n_classes):
    print("\n" + "=" * 70)
    print("STEP 6 — PSO HYPERPARAMETER SEARCH")
    print("=" * 70)

    np.random.seed(RANDOM_STATE)  # makes PSO's own randomness reproducible
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)

    def objective(params_matrix):
        """pyswarms passes a matrix of shape (n_particles, 5).
        Must return one cost per particle — lower is better, so we
        return (1 - cross-validated accuracy) for each candidate."""
        costs = []
        for row in params_matrix:
            max_depth = int(round(row[0]))
            learning_rate = float(row[1])
            n_estimators = int(round(row[2]))
            min_child_weight = int(round(row[3]))
            subsample = float(row[4])

            model = xgb.XGBClassifier(
                objective="multi:softprob",
                num_class=n_classes,
                eval_metric="mlogloss",
                max_depth=max_depth,
                learning_rate=learning_rate,
                n_estimators=n_estimators,
                min_child_weight=min_child_weight,
                subsample=subsample,
                random_state=RANDOM_STATE,
            )
            scores = cross_val_score(
                model, X_train, y_train, cv=cv, scoring="accuracy"
            )
            costs.append(1 - scores.mean())
        return np.array(costs)

    print(f"Running PSO: {N_PARTICLES} particles x {N_ITERS} iterations "
          f"(options={PSO_OPTIONS})")
    t0 = time.time()

    optimizer = ps.single.GlobalBestPSO(
        n_particles=N_PARTICLES,
        dimensions=len(PARAM_NAMES),
        options=PSO_OPTIONS,
        bounds=(LOWER_BOUNDS, UPPER_BOUNDS),
    )
    best_cost, best_position = optimizer.optimize(objective, iters=N_ITERS)

    elapsed = time.time() - t0
    print(f"\nPSO finished in {elapsed:.1f} seconds")
    print(f"Best cross-validated accuracy found: {1 - best_cost:.4f}")

    best_params = {
        "max_depth": int(round(best_position[0])),
        "learning_rate": float(best_position[1]),
        "n_estimators": int(round(best_position[2])),
        "min_child_weight": int(round(best_position[3])),
        "subsample": float(best_position[4]),
    }
    print(f"Best hyperparameters found: {best_params}")

    return best_params, 1 - best_cost, elapsed


# ---------------------------------------------------------------------------
# Step 7 — Train the final, PSO-optimized model
# ---------------------------------------------------------------------------
def train_optimized(best_params, X_train, y_train, X_test, y_test,
                     label_encoder, n_classes):
    print("\n" + "=" * 70)
    print("STEP 7 — FINAL PSO-OPTIMIZED XGBOOST MODEL")
    print("=" * 70)

    model = xgb.XGBClassifier(
        objective="multi:softprob",
        num_class=n_classes,
        eval_metric="mlogloss",
        **best_params,
        random_state=RANDOM_STATE,
    )
    model.fit(X_train, y_train)

    metrics = evaluate_model(
        model, X_test, y_test, label_encoder, "PSO-Optimized"
    )
    return model, metrics


# ---------------------------------------------------------------------------
# Per-class TP/TN/FP/FN + accuracy/precision/recall/F1 table, built off
# the same confusion matrix printed above. Used in Step 8 and again in
# the interactive testing section (Step 10).
# ---------------------------------------------------------------------------
def per_class_confusion_table(y_true_lbl, y_pred_lbl, classes):
    cm = confusion_matrix(y_true_lbl, y_pred_lbl, labels=classes)
    total = cm.sum()
    rows = []
    for i, cls in enumerate(classes):
        tp = int(cm[i, i])
        fn = int(cm[i, :].sum() - tp)
        fp = int(cm[:, i].sum() - tp)
        tn = int(total - tp - fn - fp)
        precision = tp / (tp + fp) if (tp + fp) > 0 else 0.0
        recall = tp / (tp + fn) if (tp + fn) > 0 else 0.0
        f1 = (2 * precision * recall / (precision + recall)
              if (precision + recall) > 0 else 0.0)
        acc = (tp + tn) / total if total > 0 else 0.0
        rows.append({
            "Class": cls, "TP": tp, "TN": tn, "FP": fp, "FN": fn,
            "Accuracy": round(acc, 4), "Precision": round(precision, 4),
            "Recall": round(recall, 4), "F1-score": round(f1, 4),
        })
    return pd.DataFrame(rows).set_index("Class")


# ---------------------------------------------------------------------------
# Step 8 — Evaluation helper (accuracy/precision/recall/F1 + confusion matrix)
# ---------------------------------------------------------------------------
def evaluate_model(model, X_test, y_test, label_encoder, label):
    y_pred = model.predict(X_test)
    class_labels = list(label_encoder.classes_)

    accuracy = accuracy_score(y_test, y_pred)
    precision = precision_score(y_test, y_pred, average="weighted", zero_division=0)
    recall = recall_score(y_test, y_pred, average="weighted", zero_division=0)
    f1 = f1_score(y_test, y_pred, average="weighted", zero_division=0)

    print(f"{label} Accuracy:  {accuracy:.4f}")
    print(f"{label} Precision: {precision:.4f}")
    print(f"{label} Recall:    {recall:.4f}")
    print(f"{label} F1-score:  {f1:.4f}")

    print(f"\n{label} Classification Report:")
    print(classification_report(
        y_test, y_pred, zero_division=0, target_names=class_labels
    ))

    crop_indices = sorted(pd.Series(y_test).unique())
    cm = confusion_matrix(y_test, y_pred, labels=crop_indices)
    cm_labels = [class_labels[i] for i in crop_indices]
    cm_df = pd.DataFrame(cm, index=cm_labels, columns=cm_labels)
    print(f"{label} Confusion Matrix (rows=actual, cols=predicted):")
    print(cm_df)

    # Save the confusion matrix as CSV and as a labelled heatmap PNG so it
    # can be dropped straight into the report / shown to a supervisor.
    tag = label.lower().replace(" ", "_").replace("-", "_")
    cm_df.to_csv(f"xgboost_{tag}_confusion_matrix.csv")

    y_test_lbl = [class_labels[i] for i in y_test]
    y_pred_lbl = [class_labels[i] for i in y_pred]
    detail_df = per_class_confusion_table(y_test_lbl, y_pred_lbl, cm_labels)
    print(f"\n{label} Per-Class Confusion Table (TP / TN / FP / FN + metrics):")
    print(detail_df)
    detail_df.to_csv(f"xgboost_{tag}_per_class_metrics.csv")

    plt.figure(figsize=(9, 7))
    sns.heatmap(cm_df, annot=True, fmt="d", cmap="Blues", cbar=True)
    plt.title(f"XGBoost — {label} Model — Confusion Matrix (Test Set)")
    plt.ylabel("Actual crop")
    plt.xlabel("Predicted crop")
    plt.tight_layout()
    plt.savefig(f"xgboost_{tag}_confusion_matrix.png", dpi=150)
    plt.close()

    return {
        "accuracy": accuracy, "precision": precision,
        "recall": recall, "f1": f1, "predictions": y_pred,
    }


# ---------------------------------------------------------------------------
# Step 10 — Testing: talk to the model
# ---------------------------------------------------------------------------
def run_testing_session(model, label_encoder, tag):
    """Interactive console menu:
      1) Test the model — enter the 7 feature values, get a live prediction,
         optionally confirm the real crop.
      2) Save predictions — writes the session log to CSV, and if any
         entries have a confirmed actual crop, rebuilds a live
         TP/TN/FP/FN + accuracy/precision/recall/F1 table from them.
      3) End — exits the loop.
    """
    classes = list(label_encoder.classes_)
    session_log = []

    def build_live_confusion_table():
        labeled = [r for r in session_log if r["Actual_Crop"]]
        if not labeled:
            print("No confirmed actual crops yet — nothing to build a "
                  "live confusion table from.")
            return None
        y_true_lbl = [r["Actual_Crop"] for r in labeled]
        y_pred_lbl = [r["Predicted_Crop"] for r in labeled]
        confirmed_classes = sorted(set(y_true_lbl) | set(y_pred_lbl))
        table = per_class_confusion_table(y_true_lbl, y_pred_lbl, confirmed_classes)
        print("\nLive confusion table (built from your confirmed entries):")
        print(table)
        return table

    while True:
        print("\n" + "=" * 70)
        print("TESTING — talk to the model")
        print("=" * 70)
        print("1. Test the model (enter values, get a prediction)")
        print("2. Save predictions")
        print("3. End")
        choice = input("Choose an option (1/2/3): ").strip()

        if choice == "1":
            print(f"\nEnter the {len(FEATURES)} feature values:")
            values = {}
            for feat in FEATURES:
                while True:
                    raw = input(f"  {feat}: ").strip()
                    try:
                        values[feat] = float(raw)
                        break
                    except ValueError:
                        print("  Please enter a number.")

            X_new = pd.DataFrame([values], columns=FEATURES)
            pred_enc = model.predict(X_new)[0]
            pred_label = label_encoder.inverse_transform([pred_enc])[0]
            print(f"\nPredicted crop: {pred_label}")

            print(f"What is the actual crop? Options: {', '.join(classes)}")
            actual = input("  (leave blank if unknown): ").strip()
            if actual and actual not in classes:
                print(f"  '{actual}' is not one of the known classes — "
                      f"not recorded as an actual crop.")
                actual = ""

            entry = dict(values)
            entry["Predicted_Crop"] = pred_label
            entry["Actual_Crop"] = actual
            entry["Match"] = (actual == pred_label) if actual else None
            session_log.append(entry)

        elif choice == "2":
            if not session_log:
                print("No test entries yet — nothing to save.")
                continue
            out_df = pd.DataFrame(session_log)
            fname = f"{tag}_user_testing_log.csv"
            write_header = not os.path.exists(fname)
            out_df.to_csv(fname, mode="a", index=False, header=write_header)
            print(f"Saved {len(session_log)} entr"
                  f"{'y' if len(session_log) == 1 else 'ies'} to {fname}")

            table = build_live_confusion_table()
            if table is not None:
                table.to_csv(f"{tag}_user_testing_confusion_table.csv")
                print(f"Live confusion table saved to "
                      f"{tag}_user_testing_confusion_table.csv")

        elif choice == "3":
            print("Ending testing session.")
            break

        else:
            print("Please choose 1, 2, or 3.")


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main():
    df = load_and_inspect(DATA_PATH)
    df = clean_dataset(df)
    df = handle_missing_values(df)
    X_train, X_test, y_train, y_test, label_encoder = split_dataset(df)
    n_classes = len(label_encoder.classes_)

    baseline_model, baseline_metrics = train_baseline(
        X_train, y_train, X_test, y_test, label_encoder, n_classes
    )

    best_params, pso_cv_accuracy, pso_seconds = run_pso(
        X_train, y_train, n_classes
    )

    optimized_model, optimized_metrics = train_optimized(
        best_params, X_train, y_train, X_test, y_test,
        label_encoder, n_classes
    )

    # ---- Save everything needed to reproduce or reuse the model ----
    joblib.dump(label_encoder, "label_encoder.pkl")
    joblib.dump(list(label_encoder.classes_), "class_labels.pkl")
    joblib.dump(best_params, "pso_best_params_xgboost.pkl")
    joblib.dump(baseline_metrics, "baseline_xgboost_results.pkl")
    joblib.dump(optimized_metrics, "optimized_xgboost_results.pkl")
    baseline_model.save_model("baseline_xgboost.json")
    optimized_model.save_model("optimized_xgboost.json")

    # ---- Final summary: baseline vs optimized, side by side ----
    print("\n" + "=" * 70)
    print("STEP 9 — FINAL SUMMARY: BASELINE vs PSO-OPTIMIZED (XGBoost)")
    print("=" * 70)
    summary = pd.DataFrame({
        "Baseline": {
            "Accuracy": baseline_metrics["accuracy"],
            "Precision": baseline_metrics["precision"],
            "Recall": baseline_metrics["recall"],
            "F1-score": baseline_metrics["f1"],
        },
        "PSO-Optimized": {
            "Accuracy": optimized_metrics["accuracy"],
            "Precision": optimized_metrics["precision"],
            "Recall": optimized_metrics["recall"],
            "F1-score": optimized_metrics["f1"],
        },
    }).round(4)
    print(summary)
    print(f"\nPSO cross-validated accuracy (on training folds): "
          f"{pso_cv_accuracy:.4f}")
    print(f"PSO search time: {pso_seconds:.1f} seconds")
    print(f"Best hyperparameters: {best_params}")

   

    # ---- Step 10: interactive testing ----
    print("\n" + "=" * 70)
    print("STEP 10 — TESTING: TALK TO THE MODEL")
    print("=" * 70)
    y_test_lbl = [label_encoder.classes_[i] for i in y_test]
    y_pred_lbl = [label_encoder.classes_[i] for i in optimized_metrics["predictions"]]
    print("Optimized model — per-class confusion table (held-out test set):")
    print(per_class_confusion_table(
        y_test_lbl, y_pred_lbl, list(label_encoder.classes_)
    ))
    run_testing_session(optimized_model, label_encoder, tag="xgboost_crop")


if __name__ == "__main__":
    main()
