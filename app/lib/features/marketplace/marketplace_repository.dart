import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';
class MarketplaceRepository {MarketplaceRepository(this._ref);final Ref _ref;Future<OfflineRepositorySupport>get _local async=>OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));bool _offline(DioException e)=>e.response==null||(e.response?.statusCode??0)>=500;List<Map<String,dynamic>> _rows(Object?x)=>(x is List?x:const[]).whereType<Map>().map((e)=>e.cast<String,dynamic>()).toList();
 Future<List<Map<String,dynamic>>> listings(String c,{String? listingMode,String? fulfillmentMode,int? minUnits,int? maxUnits})async{final q=<String,dynamic>{'listingMode':?listingMode,'fulfillmentMode':?fulfillmentMode,'minUnits':?minUnits,'maxUnits':?maxUnits};final key='$c:${q.toString()}';try{final r=_rows((await _ref.read(dioProvider).get<Map<String,dynamic>>('/marketplace/companies/$c/listings',queryParameters:q)).data?['items']);final l=await _local;for(final x in r) {
   l.store.put(type:'market_listing',id:'$key:${x['id']}',payload:{...x,'_key':key});
 }return r;}on DioException catch(e){if(!_offline(e))rethrow;return(await _local).store.list('market_listing').where((x)=>x['_key']==key).toList();}}
 Future<List<Map<String,dynamic>>> sources(String c)async{try{final r=_rows((await _ref.read(dioProvider).get<List<dynamic>>('/marketplace/companies/$c/sources')).data);final l=await _local;for(final x in r) {
   l.store.put(type:'market_source',id:'$c:${x['id']}',payload:{...x,'_company':c});
 }return r;}on DioException catch(e){if(!_offline(e))rethrow;return(await _local).store.list('market_source').where((x)=>x['_company']==c).toList();}}
}
final marketplaceRepositoryProvider=Provider<MarketplaceRepository>((ref)=>MarketplaceRepository(ref));
final marketplaceListingsProvider=FutureProvider.family.autoDispose<List<Map<String,dynamic>>,String>((ref,c)=>ref.read(marketplaceRepositoryProvider).listings(c));
final marketplaceSourcesProvider=FutureProvider.family.autoDispose<List<Map<String,dynamic>>,String>((ref,c)=>ref.read(marketplaceRepositoryProvider).sources(c));
