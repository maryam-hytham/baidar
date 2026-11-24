import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Runs the exported tree-ensemble models (XGBoost / LightGBM) on the device.
///
/// The JSON files in assets/models/ are exported from the trained .pkl bundles
/// (scaler + model + label encoders). Prediction mirrors the Python code exactly:
/// standard-scale the 8 features, walk every tree, add the leaf values per class,
/// then softmax.
class TreeModel {
  TreeModel._(Map<String, dynamic> json)
    : kind = json['kind'] as String,
      nClass = json['nclass'] as int,
      mean = _dl(json['mean']),
      scale = _dl(json['scale']),
      features = List<String>.from(json['features'] as List),
      soils = List<String>.from(json['soil'] as List),
      crops = List<String>.from(json['crop'] as List),
      labels = List<String>.from(json['labels'] as List),
      fallbackSoil = json['fallbackSoil'] as int,
      fallbackCrop = json['fallbackCrop'] as int,
      extra = {
        for (final e in json.entries)
          if (e.value is num) e.key: e.value as num,
      } {
    final trees = json['trees'] as List;
    final classes = json['treeClass'] as List;
    _treeClass = Int32List.fromList(classes.cast<int>());
    _roots = Int32List(trees.length);
    var total = 0;
    for (final t in trees) {
      total += ((t as List)[0] as List).length;
    }
    _feat = Int32List(total);
    _left = Int32List(total);
    _right = Int32List(total);
    _thr = Float64List(total);
    _leaf = Float64List(total);
    var o = 0;
    for (var i = 0; i < trees.length; i++) {
      final t = trees[i] as List;
      final f = t[0] as List, c = t[1] as List, l = t[2] as List, r = t[3] as List;
      final v = t[4] as List; // value of every node (leaves: the leaf value)
      _roots[i] = o;
      for (var j = 0; j < f.length; j++) {
        final leaf = (l[j] as int) == -1;
        _feat[o + j] = leaf ? -1 : f[j] as int;
        _left[o + j] = leaf ? -1 : o + (l[j] as int);
        _right[o + j] = leaf ? -1 : o + (r[j] as int);
        // XGBoost stores thresholds and leaf values as float32.
        _thr[o + j] = kind == 'xgb' ? _f32((c[j] as num).toDouble()) : (c[j] as num).toDouble();
        _leaf[o + j] = kind == 'xgb' ? _f32((v[j] as num).toDouble()) : (v[j] as num).toDouble();
      }
      o += f.length;
    }
    _base = kind == 'xgb' ? _dl(json['base']) : List<double>.filled(nClass, 0);
  }

  final String kind; // 'xgb' | 'lgb'
  final int nClass, fallbackSoil, fallbackCrop;
  final List<double> mean, scale;
  final List<String> features, soils, crops, labels;

  /// Small numeric settings from the export (e.g. fallbackRainfall, defaultEt0).
  final Map<String, num> extra;

  late final Int32List _treeClass, _roots, _feat, _left, _right;
  late final Float64List _thr, _leaf;
  late final List<double> _base;

  static List<double> _dl(Object? v) => [for (final x in v as List) (x as num).toDouble()];
  static final _buf = Float32List(1);
  static double _f32(double v) {
    _buf[0] = v;
    return _buf[0];
  }

  factory TreeModel.fromJson(Map<String, dynamic> json) => TreeModel._(json);

  List<double> _scaled(List<double> x) => List<double>.generate(x.length, (i) {
    final v = (x[i] - mean[i]) / scale[i];
    return kind == 'xgb' ? _f32(v) : v;
  });

  /// Class probabilities for one row of raw (unscaled) features in [features] order.
  List<double> predictProba(List<double> x) {
    final z = _scaled(x);
    final s = List<double>.of(_base);
    final xgb = kind == 'xgb';
    for (var t = 0; t < _roots.length; t++) {
      var i = _roots[t];
      while (_feat[i] != -1) {
        final v = z[_feat[i]];
        i = (xgb ? v < _thr[i] : v <= _thr[i]) ? _left[i] : _right[i];
      }
      s[_treeClass[t]] += _leaf[i];
    }
    final mx = s.reduce(math.max);
    final e = [for (final v in s) math.exp(v - mx)];
    final sum = e.reduce((a, b) => a + b);
    return [for (final v in e) v / sum];
  }

  /// How much each feature pushed class [cls]'s score up (+) or down (−) for input [x].
  /// Saabas method: along each tree's decision path, the change in node value at a split is
  /// credited to that split's feature. The parts add up exactly to the class score.
  List<double> contributions(List<double> x, int cls) {
    final z = _scaled(x);
    final out = List<double>.filled(x.length, 0);
    final xgb = kind == 'xgb';
    for (var t = 0; t < _roots.length; t++) {
      if (_treeClass[t] != cls) continue;
      var i = _roots[t];
      while (_feat[i] != -1) {
        final v = z[_feat[i]];
        final next = (xgb ? v < _thr[i] : v <= _thr[i]) ? _left[i] : _right[i];
        out[_feat[i]] += _leaf[next] - _leaf[i];
        i = next;
      }
    }
    return out;
  }

  int soilCode(String? name) {
    final i = name == null ? -1 : soils.indexOf(name);
    return i < 0 ? fallbackSoil : i;
  }

  int cropCode(String? name) {
    final i = name == null ? -1 : crops.indexOf(name);
    return i < 0 ? fallbackCrop : i;
  }
}

/// Loads both models once (in a background isolate where available).
class Models {
  Models._();

  static TreeModel? fertilizer, irrigation;
  static Future<void>? _loading;

  static bool get loaded => fertilizer != null && irrigation != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    // One at a time, and the text is dropped once parsed, to keep memory low on phones and browsers.
    irrigation = TreeModel.fromJson(
      await compute(_decode, await rootBundle.loadString('assets/models/irrigation_model.json', cache: false)),
    );
    fertilizer = TreeModel.fromJson(
      await compute(_decode, await rootBundle.loadString('assets/models/fertilizer_model.json', cache: false)),
    );
  }

  static Map<String, dynamic> _decode(String s) => jsonDecode(s) as Map<String, dynamic>;

  /// For tests: set models directly.
  @visibleForTesting
  static void set(TreeModel fert, TreeModel irr) {
    fertilizer = fert;
    irrigation = irr;
    _loading = Future.value();
  }
}
