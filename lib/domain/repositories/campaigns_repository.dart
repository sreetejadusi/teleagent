import '../entities/campaign_entity.dart';

abstract class CampaignsRepository {
  List<CampaignEntity> getAllNewestFirst();
  CampaignEntity? getById(String id);
  CampaignEntity? getActiveBannerCampaign();
  Future<void> save(CampaignEntity campaign);
  Future<void> delete(String campaignId);
}
