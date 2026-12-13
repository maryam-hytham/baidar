"""
Smart Soil Sense — Soil Health Classifier — Sohar / Al-Batinah Project
Algorithm: LightGBM optimized with Particle Swarm Optimization (PSO)

"""

import os
import time

import joblib
import lightgbm as lgb
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import pyswarms as ps
import seaborn as sns
from sklearn.metrics import (
    accuracy_score, classification_report, confusion_matrix,
    f1_score, precision_score, recall_score,
)
from sklearn.model_selection import (
    StratifiedKFold, cross_val_score, train_test_split,
)
from sklearn.preprocessing import LabelEncoder, StandardScaler

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
DATA_PATH = "soil_health_dataset_final.csv"
ACTIVE_FEATURES = ["pH", "ECe_dSm", "OM_pct", "Moisture_pct", "P_mgkg", "K_mgkg"]
LABEL_COL = "Soil_Health_Class"
CLASSES = ["Healthy", "Stressed", "Nutrient_Deficient", "Critical"]
RANDOM_STATE = 42
TEST_SIZE = 0.30

# PSO search space for LightGBM: [num_leaves, max_depth, learning_rate,
# n_estimators, min_child_samples] — same bounds and swarm settings
# (10 particles, 12 iterations, w=0.9, c1=0.5, c2=0.3) already established
# in the project's LightGBM pipeline script.
PARAM_NAMES = ["num_leaves", "max_depth", "learning_rate",
               "n_estimators", "min_child_samples"]
LOWER_BOUNDS = np.array([15, 3, 0.01, 50, 5])
UPPER_BOUNDS = np.array([127, 12, 0.30, 400, 40])
N_PARTICLES = 10
N_ITERS = 12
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
    print("Class distribution:")
    print(df[LABEL_COL].value_counts(), "\n")
    print("Active feature summary statistics:")
    print(df[ACTIVE_FEATURES].describe().round(2))
    return df


# ---------------------------------------------------------------------------
# Step 2 — Preprocess (drop rows missing active features)
# ---------------------------------------------------------------------------
def preprocess(df):
    print("\n" + "=" * 70)
    print("STEP 2 — PREPROCESS")
    print("=" * 70)

    n_before = len(df)
    print("Missing values per active feature (before dropping):")
    print(df[ACTIVE_FEATURES].isnull().sum())

    df = df.dropna(subset=ACTIVE_FEATURES).reset_index(drop=True)
    print(f"\nDropped {n_before - len(df)} rows with missing active-feature "
          f"values ({n_before} -> {len(df)} rows)")

    print("\nClass distribution after dropping missing rows:")
    print(df[LABEL_COL].value_counts())
    return df


# ---------------------------------------------------------------------------
# Step 3 — Train/test split (70/30, stratified) + Step 4 — scale + encode
# ---------------------------------------------------------------------------
def split_scale_encode(df):
    print("\n" + "=" * 70)
    print("STEP 3-4 — TRAIN/TEST SPLIT (70% / 30%) + SCALING + LABEL ENCODING")
    print("=" * 70)

    X = df[ACTIVE_FEATURES].copy()
    y = df[LABEL_COL].copy()

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=TEST_SIZE, random_state=RANDOM_STATE, stratify=y
    )

    print(f"Training set: {X_train.shape[0]} rows")
    print(f"Testing set:  {X_test.shape[0]} rows")
    print("\nTraining set class distribution:")
    print(y_train.value_counts())
    print("\nTesting set class distribution:")
    print(y_test.value_counts())

    # StandardScaler fit on TRAIN only. LightGBM is scale-invariant, so this
    # doesn't change predictions -- kept for a consistent PSO search space
    # and pipeline parity with non-tree models.
    scaler = StandardScaler()
    X_train_s = pd.DataFrame(scaler.fit_transform(X_train),
                              columns=ACTIVE_FEATURES, index=X_train.index)
    X_test_s = pd.DataFrame(scaler.transform(X_test),
                             columns=ACTIVE_FEATURES, index=X_test.index)

    le = LabelEncoder().fit(CLASSES)
    y_train_enc = le.transform(y_train)
    y_test_enc = le.transform(y_test)

    return X_train_s, X_test_s, y_train_enc, y_test_enc, le, scaler


# ---------------------------------------------------------------------------
# Step 5 — Baseline model (default hyperparameters)
# ---------------------------------------------------------------------------
def train_baseline(X_train, y_train, X_test, y_test, le):
    print("\n" + "=" * 70)
    print("STEP 5 — BASELINE LIGHTGBM (default hyperparameters)")
    print("=" * 70)

    model = lgb.LGBMClassifier(
        objective="multiclass", num_class=len(CLASSES),
        random_state=RANDOM_STATE, verbosity=-1,
    )
    model.fit(X_train, y_train)

    metrics = evaluate_model(model, X_test, y_test, le, "Baseline")
    return model, metrics


# ---------------------------------------------------------------------------
# Step 6 — PSO hyperparameter search
# ---------------------------------------------------------------------------
def run_pso(X_train, y_train):
    print("\n" + "=" * 70)
    print("STEP 6 — PSO HYPERPARAMETER SEARCH")
    print("=" * 70)

    np.random.seed(RANDOM_STATE)  # PSO has no seed param; seed numpy's global RNG
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)

    def objective(params_matrix):
        """pyswarms passes a matrix of shape (n_particles, 5).
        Must return one cost per particle — lower is better, so we
        return (1 - cross-validated accuracy) for each candidate."""
        costs = []
        for row in params_matrix:
            num_leaves = int(round(row[0]))
            max_depth = int(round(row[1]))
            learning_rate = float(row[2])
            n_estimators = int(round(row[3]))
            min_child_samples = int(round(row[4]))

            model = lgb.LGBMClassifier(
                objective="multiclass", num_class=len(CLASSES),
                num_leaves=num_leaves, max_depth=max_depth,
                learning_rate=learning_rate, n_estimators=n_estimators,
                min_child_samples=min_child_samples,
                random_state=RANDOM_STATE, verbosity=-1,
            )
            scores = cross_val_score(
                model, X_train, y_train, cv=cv, scoring="accuracy", n_jobs=1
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
        "num_leaves": int(round(best_position[0])),
        "max_depth": int(round(best_position[1])),
        "learning_rate": float(best_position[2]),
        "n_estimators": int(round(best_position[3])),
        "min_child_samples": int(round(best_position[4])),
    }
    print(f"Best hyperparameters found: {best_params}")

    return best_params, 1 - best_cost, elapsed


# ---------------------------------------------------------------------------
# Step 7 — Train the final, PSO-optimized model
# ---------------------------------------------------------------------------
def train_optimized(best_params, X_train, y_train, X_test, y_test, le):
    print("\n" + "=" * 70)
    print("STEP 7 — FINAL PSO-OPTIMIZED LIGHTGBM MODEL")
    print("=" * 70)

    model = lgb.LGBMClassifier(
        objective="multiclass", num_class=len(CLASSES),
        **best_params, random_state=RANDOM_STATE, verbosity=-1,
    )
    model.fit(X_train, y_train)

    metrics = evaluate_model(model, X_test, y_test, le, "PSO-Optimized")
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
def evaluate_model(model, X_test, y_test, le, label):
    y_pred = model.predict(X_test)
    y_test_lbl = le.inverse_transform(y_test)
    y_pred_lbl = le.inverse_transform(y_pred)

    accuracy = accuracy_score(y_test, y_pred)
    precision = precision_score(y_test, y_pred, average="weighted", zero_division=0)
    recall = recall_score(y_test, y_pred, average="weighted", zero_division=0)
    f1 = f1_score(y_test, y_pred, average="weighted", zero_division=0)

    print(f"{label} Accuracy:  {accuracy:.4f}")
    print(f"{label} Precision: {precision:.4f}")
    print(f"{label} Recall:    {recall:.4f}")
    print(f"{label} F1-score:  {f1:.4f}")

    print(f"\n{label} Classification Report:")
    print(classification_report(y_test_lbl, y_pred_lbl, digits=4, zero_division=0))

    cm = confusion_matrix(y_test_lbl, y_pred_lbl, labels=CLASSES)
    cm_df = pd.DataFrame(cm, index=CLASSES, columns=CLASSES)
    print(f"{label} Confusion Matrix (rows=actual, cols=predicted):")
    print(cm_df)

    tag = label.lower().replace(" ", "_").replace("-", "_")
    cm_df.to_csv(f"lightgbm_{tag}_confusion_matrix.csv")

    detail_df = per_class_confusion_table(y_test_lbl, y_pred_lbl, CLASSES)
    print(f"\n{label} Per-Class Confusion Table (TP / TN / FP / FN + metrics):")
    print(detail_df)
    detail_df.to_csv(f"lightgbm_{tag}_per_class_metrics.csv")

    plt.figure(figsize=(7.5, 6))
    sns.heatmap(cm_df, annot=True, fmt="d", cmap="Blues", cbar=True)
    plt.title(f"LightGBM — {label} Model — Confusion Matrix (Test Set)")
    plt.ylabel("Actual class")
    plt.xlabel("Predicted class")
    plt.xticks(rotation=30, ha="right")
    plt.tight_layout()
    plt.savefig(f"lightgbm_{tag}_confusion_matrix.png", dpi=150)
    plt.close()

    return {
        "accuracy": accuracy, "precision": precision,
        "recall": recall, "f1": f1, "predictions": y_pred,
    }


# ---------------------------------------------------------------------------
# Step 10 — Testing: talk to the model
# ---------------------------------------------------------------------------
def run_testing_session(model, scaler, le, tag):
    """Interactive console menu:
      1) Test the model — enter the 6 feature values, get a live prediction,
         optionally confirm the real class.
      2) Save predictions — writes the session log to CSV, and if any
         entries have a confirmed actual class, rebuilds a live
         TP/TN/FP/FN + accuracy/precision/recall/F1 table from them.
      3) End — exits the loop.
    """
    session_log = []

    def build_live_confusion_table():
        labeled = [r for r in session_log if r["Actual_Class"]]
        if not labeled:
            print("No confirmed actual classes yet — nothing to build a "
                  "live confusion table from.")
            return None
        y_true_lbl = [r["Actual_Class"] for r in labeled]
        y_pred_lbl = [r["Predicted_Class"] for r in labeled]
        table = per_class_confusion_table(y_true_lbl, y_pred_lbl, CLASSES)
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
            print(f"\nEnter the {len(ACTIVE_FEATURES)} feature values:")
            values = {}
            for feat in ACTIVE_FEATURES:
                while True:
                    raw = input(f"  {feat}: ").strip()
                    try:
                        values[feat] = float(raw)
                        break
                    except ValueError:
                        print("  Please enter a number.")

            X_new = pd.DataFrame([values], columns=ACTIVE_FEATURES)
            X_new_s = scaler.transform(X_new)
            pred_enc = model.predict(X_new_s)[0]
            pred_label = le.inverse_transform([pred_enc])[0]
            print(f"\nPredicted Soil_Health_Class: {pred_label}")

            print(f"What is the actual class? Options: {', '.join(CLASSES)}")
            actual = input("  (leave blank if unknown): ").strip()
            if actual and actual not in CLASSES:
                print(f"  '{actual}' is not one of {CLASSES} — "
                      f"not recorded as an actual class.")
                actual = ""

            entry = dict(values)
            entry["Predicted_Class"] = pred_label
            entry["Actual_Class"] = actual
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
    df = preprocess(df)
    X_train, X_test, y_train, y_test, le, scaler = split_scale_encode(df)

    baseline_model, baseline_metrics = train_baseline(
        X_train, y_train, X_test, y_test, le
    )

    best_params, pso_cv_accuracy, pso_seconds = run_pso(X_train, y_train)

    optimized_model, optimized_metrics = train_optimized(
        best_params, X_train, y_train, X_test, y_test, le
    )

    # ---- Save everything needed to reproduce or reuse the model ----
    joblib.dump(scaler, "scaler_lightgbm.joblib")
    joblib.dump(le, "label_encoder_lightgbm.joblib")
    joblib.dump(best_params, "pso_best_params_lightgbm.pkl")
    joblib.dump(baseline_metrics, "baseline_lightgbm_results.pkl")
    joblib.dump(optimized_metrics, "optimized_lightgbm_results.pkl")
    joblib.dump(baseline_model, "model_baseline_lightgbm.joblib")
    joblib.dump(optimized_model, "model_pso_lightgbm.joblib")

    # ---- Feature importance (which sensor readings drive predictions) ----
    imp = pd.Series(optimized_model.feature_importances_,
                     index=ACTIVE_FEATURES).sort_values()
    plt.figure(figsize=(7, 4.5))
    imp.plot.barh(color="#2b6f8e")
    plt.xlabel("Split count (feature importance)")
    plt.title("PSO + LightGBM — Feature Importance")
    plt.tight_layout()
    plt.savefig("lightgbm_feature_importance.png", dpi=150)
    plt.close()

    # ---- Final summary: baseline vs optimized, side by side ----
    print("\n" + "=" * 70)
    print("STEP 9 — FINAL SUMMARY: BASELINE vs PSO-OPTIMIZED (LightGBM)")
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

    print("\nIMPORTANT CAVEAT (carried over from the project documentation): "
          "Nutrient_Deficient and Critical-via-EC are deterministic "
          "functions of these same 6 features (Liebig's Law / EC "
          "overrides). High accuracy on this test set partly reflects "
          "rule-recoverability from the labeling logic itself, not a "
          "generalization guarantee on noisy real-world sensor data.")



    # ---- Step 10: interactive testing ----
    print("\n" + "=" * 70)
    print("STEP 10 — TESTING: TALK TO THE MODEL")
    print("=" * 70)
    print("Optimized model — per-class confusion table (held-out test set):")
    print(per_class_confusion_table(
        le.inverse_transform(y_test),
        le.inverse_transform(optimized_metrics["predictions"]),
        CLASSES,
    ))
    run_testing_session(optimized_model, scaler, le, tag="lightgbm")


if __name__ == "__main__":
    main()
