"""Export the trained .pkl bundles to assets/models/*.json.

Usage: python tool/export_models.py assets/models fertilizer_winner_bundle.pkl irrigation_winner_bundle.pkl
(needs: joblib scikit-learn xgboost lightgbm numpy). Also writes model_cases.json test cases; move it to test/fixtures/.
"""
import joblib, json, warnings, numpy as np, sys
warnings.filterwarnings('ignore')
out=sys.argv[1]
def g9(x): return float(f'{np.float32(x):.9g}')
b=joblib.load(sys.argv[2]); m=b['model']; bst=m.get_booster()
js=json.loads(bst.save_raw('json').decode()); lm=js['learner']['learner_model_param']; gb=js['learner']['gradient_booster']['model']
bs=json.loads(lm['base_score']) if lm['base_score'].startswith('[') else [float(lm['base_score'])]*int(lm['num_class'])
def node_means(t):
    # Expected value of every node = leaf values averaged by training cover (sum_hessian),
    # the same quantity XGBoost uses for pred_contribs(approx_contribs=True).
    L,R,H,C=t['left_children'],t['right_children'],t['sum_hessian'],t['split_conditions']
    out=[0.0]*len(L)
    def rec(i):
        if L[i]==-1: out[i]=C[i]; return
        rec(L[i]); rec(R[i])
        hl,hr=H[L[i]],H[R[i]]
        out[i]=(hl*out[L[i]]+hr*out[R[i]])/(hl+hr) if hl+hr>0 else 0.0
    rec(0); return out
trees=[[t['split_indices'],[0 if t['left_children'][j]==-1 else g9(c) for j,c in enumerate(t['split_conditions'])],t['left_children'],t['right_children'],[g9(w) for w in node_means(t)]] for t in gb['trees']]
fert={'kind':'xgb','nclass':int(lm['num_class']),'base':bs,'treeClass':gb['tree_info'],'trees':trees,
 'mean':b['scaler'].mean_.tolist(),'scale':b['scaler'].scale_.tolist(),'features':b['feature_order'],
 'soil':list(b['le_soil'].classes_),'crop':list(b['le_crop'].classes_),'labels':list(b['le_fert'].classes_),
 'fallbackSoil':b['fallback_soil_code'],'fallbackCrop':b['fallback_crop_code']}
b2=joblib.load(sys.argv[3]); m2=b2['model']; d=m2.booster_.dump_model(); nc=d['num_class']
def flat(node,F,T,L,R,V):
    # returns (index, count); node value = leaf values averaged by training sample count
    i=len(F); F.append(-1);T.append(0.0);L.append(-1);R.append(-1);V.append(0.0)
    if 'split_index' not in node: V[i]=node.get('leaf_value',0.0); return i, node.get('leaf_count',1)
    assert node['decision_type']=='<='
    F[i]=node['split_feature'];T[i]=node['threshold']
    L[i],cl=flat(node['left_child'],F,T,L,R,V); R[i],cr=flat(node['right_child'],F,T,L,R,V)
    V[i]=(cl*V[L[i]]+cr*V[R[i]])/(cl+cr) if cl+cr>0 else node['internal_value']
    return i, cl+cr
lt=[]
for t in d['tree_info']:
    F,T,L,R,V=[],[],[],[],[]; flat(t['tree_structure'],F,T,L,R,V); lt.append([F,T,L,R,V])
irr={'kind':'lgb','nclass':nc,'treeClass':[k%nc for k in range(len(lt))],'trees':lt,
 'mean':b2['scaler'].mean_.tolist(),'scale':b2['scaler'].scale_.tolist(),'features':b2['feature_order'],
 'soil':list(b2['le_soil'].classes_),'crop':list(b2['le_crop'].classes_),'labels':[str(c) for c in m2.classes_],
 'fallbackSoil':b2['fallback_soil_code'],'fallbackCrop':b2['fallback_crop_code'],
 'fallbackRainfall':b2['fallback_rainfall'],'fallbackSunlight':b2['fallback_sunlight_hours'],'defaultEt0':float(b2['scaler'].mean_[5])}
json.dump(fert,open(out+'/fertilizer_model.json','w'),separators=(',',':'))
json.dump(irr,open(out+'/irrigation_model.json','w'),separators=(',',':'))
# test vectors from the ORIGINAL models
rng=np.random.default_rng(7); cases={}
for name,mod,mm,sc,ns,nc_ in [('fertilizer',fert,m,b['scaler'],len(fert['soil']),len(fert['crop'])),('irrigation',irr,m2,b2['scaler'],len(irr['crop']),len(irr['soil']))]:
    X=np.column_stack([rng.normal(mu,sd,40) for mu,sd in zip(mod['mean'],mod['scale'])]).round(2)
    X[:,6]=rng.integers(0,ns,40); X[:,7]=rng.integers(0,nc_,40)
    P=mm.predict_proba(sc.transform(X))
    if name=='fertilizer':
        import xgboost as xgb
        C=mm.get_booster().predict(xgb.DMatrix(sc.transform(X)),pred_contribs=True,approx_contribs=True)
        cases[name]=[{'x':list(map(float,x)),'p':list(map(float,p)),'c':list(map(float,C[i,int(np.argmax(p)),:8]))} for i,(x,p) in enumerate(zip(X,P))]
    else:
        cases[name]=[{'x':list(map(float,x)),'p':list(map(float,p))} for x,p in zip(X,P)]
json.dump(cases,open(out+'/model_cases.json','w'))
print('ok')
