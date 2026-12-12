import 'dart:convert';
import '../core/database/database_helper.dart';

class AppDraftModel {
  final int? id;
  final String draftType; // 'sale', 'product', 'customer', 'supplier'
  final String title;
  final Map<String, dynamic> payload;
  final String updatedAt;

  AppDraftModel({
    this.id,
    required this.draftType,
    required this.title,
    required this.payload,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'draft_type': draftType,
      'title': title,
      'payload_json': jsonEncode(payload),
      'updated_at': updatedAt,
    };
  }

  factory AppDraftModel.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic> decoded = {};
    try {
      decoded = jsonDecode(map['payload_json'] as String? ?? '{}') as Map<String, dynamic>;
    } catch (_) {}

    return AppDraftModel(
      id: map['id'] as int?,
      draftType: map['draft_type'] as String? ?? 'sale',
      title: map['title'] as String? ?? 'Draft',
      payload: decoded,
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}

class DraftService {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<int> saveDraft({
    required String draftType,
    required String title,
    required Map<String, dynamic> payload,
  }) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    return await db.insert('app_drafts', {
      'draft_type': draftType,
      'title': title,
      'payload_json': jsonEncode(payload),
      'updated_at': now,
    });
  }

  Future<List<AppDraftModel>> getDrafts({String? draftType}) async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'app_drafts',
      where: draftType != null ? 'draft_type = ?' : null,
      whereArgs: draftType != null ? [draftType] : null,
      orderBy: 'updated_at DESC',
    );
    return maps.map((m) => AppDraftModel.fromMap(m)).toList();
  }

  Future<void> deleteDraft(int id) async {
    final db = await _dbHelper.database;
    await db.delete('app_drafts', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearAllDrafts() async {
    final db = await _dbHelper.database;
    await db.delete('app_drafts');
  }
}
