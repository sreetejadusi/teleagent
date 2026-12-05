import 'package:hive/hive.dart';
import '../../domain/entities/campaign_entity.dart';
import '../../domain/repositories/campaigns_repository.dart';
import '../models/hive_adapters.dart';

class HiveCampaignsRepository implements CampaignsRepository {
  final Box<CampaignModel> _box;

  HiveCampaignsRepository(this._box);

  @override
  List<CampaignEntity> getAllNewestFirst() {
    final list = _box.values.map((m) => m.toEntity()).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  CampaignEntity? getById(String id) => _box.get(id)?.toEntity();

  @override
  CampaignEntity? getActiveBannerCampaign() {
    final list = getAllNewestFirst();
    for (final c in list) {
      if (c.status.isActiveBannerVisible) {
        return c;
      }
    }
    return null;
  }

  @override
  Future<void> save(CampaignEntity campaign) async {
    await _box.put(campaign.id, CampaignModel.fromEntity(campaign));
  }

  @override
  Future<void> delete(String campaignId) async {
    await _box.delete(campaignId);
  }
}
