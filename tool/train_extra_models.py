"""Train the Soil Health and Crop Recommendation models and export them for the app.

Usage (from the project root):
    python tool/train_extra_models.py assets/models

Needs: pandas scikit-learn xgboost lightgbm numpy joblib.

For each task it trains LightGBM and XGBoost on the same 70/30 stratified split the ml/ scripts use,
keeps the more accurate one, and writes assets/models/soil_health_model.json and crop_model.json in
the same format as fertilizer_model.json / irrigation_model.json (read by lib/logic/ml.dart).
It also writes test/fixtures/extra_model_cases.json (Python probabilities the Dart tests compare to).

The hyper-parameters below are fixed, sensible values. To use your PSO-tuned models instead, put the
best PSO parameters into PARAMS, or export your own .pkl with the same bundle layout.
"""
import json, sys, warnings
import numpy as np, pandas as pd, lightgbm as lgb, xgboost as xgb
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import LabelEncoder, StandardScaler

warnings.filterwarnings('ignore')
OUT = sys.argv[1] if len(sys.argv) > 1 else 'assets/models'
SEED = 42

TASKS = {
    'crop': dict(
        csv='ml/crop_model/oman_crop_dataset_final.csv',
        features=['N', 'P', 'K', 'temperature', 'humidity', 'ph', 'rainfall'],
        label='label', file='crop_model.json'),
    'soil_health': dict(
        csv='ml/soil_health_model/soil_health_dataset_final.csv',
        features=['pH', 'ECe_dSm', 'OM_pct', 'Moisture_pct', 'P_mgkg', 'K_mgkg'],
        label='Soil_Health_Class', file='soil_health_model.json'),
}
PARAMS = {
    'lgb': dict(num_leaves=31, max_depth=8, learning_rate=0.1, n_estimators=120, min_child_samples=10),
    'xgb': dict(max_depth=6, learning_rate=0.15, n_estimators=100, subsample=0.9, colsample_bytree=0.9),
}


def g9(x): return float(f'{np.float32(x):.9g}')


def node_means_xgb(t):
    L, R, H, C = t['left_children'], t['right_children'], t['sum_hessian'], t['split_conditions']
    out = [0.0] * len(L)
    def rec(i):
        if L[i] == -1: out[i] = C[i]; return
        rec(L[i]); rec(R[i])
        hl, hr = H[L[i]], H[R[i]]
        out[i] = (hl * out[L[i]] + hr * out[R[i]]) / (hl + hr) if hl + hr > 0 else 0.0
    rec(0); return out


def export_xgb(model):
    js = json.loads(model.get_booster().save_raw('json').decode())
    lm = js['learner']['learner_model_param']; gb = js['learner']['gradient_booster']['model']
    nc = max(1, int(lm['num_class']))  # a regression model reports 0 classes
    bs = json.loads(lm['base_score']) if lm['base_score'].startswith('[') else [float(lm['base_score'])] * nc
    trees = [[t['split_indices'],
              [0 if t['left_children'][j] == -1 else g9(c) for j, c in enumerate(t['split_conditions'])],
              t['left_children'], t['right_children'], [g9(w) for w in node_means_xgb(t)]] for t in gb['trees']]
    return dict(kind='xgb', nclass=nc, base=bs, treeClass=gb['tree_info'], trees=trees)


def flat(node, F, T, L, R, V):
    i = len(F); F.append(-1); T.append(0.0); L.append(-1); R.append(-1); V.append(0.0)
    if 'split_index' not in node:
        V[i] = node.get('leaf_value', 0.0); return i, node.get('leaf_count', 1)
    assert node['decision_type'] == '<='
    F[i] = node['split_feature']; T[i] = node['threshold']
    L[i], cl = flat(node['left_child'], F, T, L, R, V); R[i], cr = flat(node['right_child'], F, T, L, R, V)
    V[i] = (cl * V[L[i]] + cr * V[R[i]]) / (cl + cr) if cl + cr > 0 else node['internal_value']
    return i, cl + cr


def export_lgb(model):
    d = model.booster_.dump_model(); nc = d['num_class']; lt = []
    for t in d['tree_info']:
        F, T, L, R, V = [], [], [], [], []; flat(t['tree_structure'], F, T, L, R, V); lt.append([F, T, L, R, V])
    return dict(kind='lgb', nclass=nc, treeClass=[k % nc for k in range(len(lt))], trees=lt)


def walk(js, z):
    """Re-implements lib/logic/ml.dart predictProba in numpy, to prove the JSON export is faithful."""
    xg = js['kind'] == 'xgb'
    s = np.array(js['base'] if xg else [0.0] * js['nclass'], dtype=float)
    for t, c in zip(js['trees'], js['treeClass']):
        F, T, L, R, V = t; i = 0
        while L[i] != -1:
            v = np.float32(z[F[i]]) if xg else z[F[i]]
            thr = np.float32(T[i]) if xg else T[i]
            i = L[i] if ((v < thr) if xg else (v <= thr)) else R[i]
        s[c] += np.float32(V[i]) if xg else V[i]
    e = np.exp(s - s.max()); return e / e.sum()


cases = {}
for name, cfg in TASKS.items():
    df = pd.read_csv(cfg['csv'])
    if name == 'crop':
        df = df.drop_duplicates()
        for c in df.select_dtypes('number').columns: df[c] = df[c].fillna(df[c].mean())
    else:
        df = df.dropna(subset=cfg['features']).reset_index(drop=True)
    X, y = df[cfg['features']], df[cfg['label']]
    Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.30, random_state=SEED, shuffle=True, stratify=y)
    sc = StandardScaler().fit(Xtr)
    le = LabelEncoder().fit(sorted(y.unique()))
    ytr_e, yte_e = le.transform(ytr), le.transform(yte)
    Ztr, Zte = sc.transform(Xtr), sc.transform(Xte)
    cand = {
        'lgb': lgb.LGBMClassifier(**PARAMS['lgb'], random_state=SEED, verbose=-1),
        'xgb': xgb.XGBClassifier(**PARAMS['xgb'], random_state=SEED, eval_metric='mlogloss'),
    }
    res = {}
    for k, m in cand.items():
        m.fit(Ztr, ytr_e); p = m.predict(Zte)
        res[k] = (accuracy_score(yte_e, p), f1_score(yte_e, p, average='weighted'))
        print(f'{name:12s} {k}: acc={res[k][0]:.4f} f1={res[k][1]:.4f}')
    best = max(res, key=lambda k: res[k][0])
    m = cand[best]; js = export_xgb(m) if best == 'xgb' else export_lgb(m)
    js.update(mean=sc.mean_.tolist(), scale=sc.scale_.tolist(), features=cfg['features'],
              labels=[str(c) for c in le.classes_], soil=[], crop=[], fallbackSoil=0, fallbackCrop=0,
              accuracy=round(res[best][0] * 100, 2), f1=round(res[best][1], 4), nTrain=int(len(Xtr)), nTest=int(len(Xte)))
    if name == 'crop': js['fallbackRainfall'] = round(float(df['rainfall'].median()), 1)
    json.dump(js, open(f'{OUT}/{cfg["file"]}', 'w'), separators=(',', ':'))
    print(f'  -> {cfg["file"]}: {best}, {len(js["trees"])} trees')
    # test vectors from the ORIGINAL model, plus a check that the JSON walk matches it
    rng = np.random.default_rng(7); idx = rng.choice(len(Xte), 30, replace=False); rows = []
    for i in idx:
        x = Xte.iloc[i].values.astype(float); z = sc.transform(x.reshape(1, -1))[0]
        p = m.predict_proba(z.reshape(1, -1))[0]
        assert np.abs(walk(js, z) - p).max() < 1e-5, 'export does not match the trained model'
        rows.append({'x': list(map(float, x)), 'p': list(map(float, p))})
    cases[name] = rows
    print('  export verified on 30 rows (max diff < 1e-5)')
json.dump(cases, open('test/fixtures/extra_model_cases.json', 'w'), separators=(',', ':'))


# ---------------------------------------------------------------------------
# Soil health SCORE (0-100): the number inside the ring on the Home card.
# A regression on the dataset's Composite_Score (x100), same inputs and same split as the class model.
# ---------------------------------------------------------------------------
from sklearn.metrics import mean_absolute_error, r2_score
cfg = TASKS['soil_health']
df = pd.read_csv(cfg['csv']).dropna(subset=cfg['features']).reset_index(drop=True)
X, y = df[cfg['features']], df['Composite_Score'] * 100
Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.30, random_state=SEED, shuffle=True, stratify=df[cfg['label']])
sc = StandardScaler().fit(Xtr)
Ztr, Zte = sc.transform(Xtr), sc.transform(Xte)
cand = {
    'lgb': lgb.LGBMRegressor(num_leaves=31, learning_rate=0.1, n_estimators=250, min_child_samples=8, random_state=SEED, verbose=-1),
    'xgb': xgb.XGBRegressor(max_depth=6, learning_rate=0.1, n_estimators=250, subsample=0.9, colsample_bytree=0.9, random_state=SEED),
}
res = {}
for k, m in cand.items():
    m.fit(Ztr, ytr); p = m.predict(Zte)
    res[k] = (mean_absolute_error(yte, p), r2_score(yte, p))
    print(f'soil score {k}: MAE={res[k][0]:.2f} points, R2={res[k][1]:.4f}')
best = min(res, key=lambda k: res[k][0])
m = cand[best]; js = export_xgb(m) if best == 'xgb' else export_lgb(m)


def walk_raw(js, z):
    xg = js['kind'] == 'xgb'
    t0 = np.array(js['base'] if xg else [0.0], dtype=float)
    for t, c in zip(js['trees'], js['treeClass']):
        F, T, L, R, V = t; i = 0
        while L[i] != -1:
            v = np.float32(z[F[i]]) if xg else z[F[i]]
            thr = np.float32(T[i]) if xg else T[i]
            i = L[i] if ((v < thr) if xg else (v <= thr)) else R[i]
        t0[0] += np.float32(V[i]) if xg else V[i]
    return float(t0[0])


js.update(mean=sc.mean_.tolist(), scale=sc.scale_.tolist(), features=cfg['features'], labels=['score'],
          soil=[], crop=[], fallbackSoil=0, fallbackCrop=0,
          mae=round(res[best][0], 2), r2=round(res[best][1], 4), nTrain=int(len(Xtr)), nTest=int(len(Xte)))
json.dump(js, open(f'{OUT}/soil_score_model.json', 'w'), separators=(',', ':'))
print(f'  -> soil_score_model.json: {best}, {len(js["trees"])} trees')
rng = np.random.default_rng(7); idx = rng.choice(len(Xte), 30, replace=False); rows = []
for i in idx:
    x = Xte.iloc[i].values.astype(float); z = sc.transform(x.reshape(1, -1))[0]
    want = float(m.predict(z.reshape(1, -1))[0])
    assert abs(walk_raw(js, z) - want) < 1e-3, 'score export does not match the trained model'
    rows.append({'x': list(map(float, x)), 'y': want})
cases['soil_score'] = rows
json.dump(cases, open('test/fixtures/extra_model_cases.json', 'w'), separators=(',', ':'))
print('  score export verified on 30 rows')
