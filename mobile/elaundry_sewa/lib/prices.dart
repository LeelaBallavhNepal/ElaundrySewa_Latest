import 'models.dart';
import 'place.dart';
import 'state.dart';

/// One laundry's price for one item.
class ShopPrice {
  ShopPrice.fromJson(Json j)
    : id = j['id'],
      name = j['name'],
      logo = j['logo'],
      price = (j['price'] as num).toDouble(),
      rating = (j['rating'] as num?)?.toDouble(),
      ratings = j['ratings'] ?? 0,
      km = (j['km'] as num?)?.toDouble();
  final String id, name;
  final String? logo;
  final double price;
  final double? rating, km;
  final int ratings;
}

/// The same item at every open laundry, cheapest first.
class PriceRow {
  PriceRow.fromJson(Json j)
    : name = j['name'],
      category = j['category'],
      service = j['service'],
      low = (j['low'] as num).toDouble(),
      high = (j['high'] as num).toDouble(),
      average = (j['average'] as num).toDouble(),
      shops = [for (final s in j['shops']) ShopPrice.fromJson(s)];
  final String name, category, service;
  final double low, high, average;
  final List<ShopPrice> shops;
}

class Deal {
  Deal.fromJson(Json j)
    : name = j['name'],
      service = j['service'],
      shop = ShopPrice.fromJson(j['shop']),
      average = (j['average'] as num).toDouble(),
      savePercent = j['savePercent'];
  final String name, service;
  final ShopPrice shop;

  /// What the other laundries charge on average.
  final double average;
  final int savePercent;
}

class ServicePrice {
  ServicePrice.fromJson(Json j) : name = j['name'], from = (j['from'] as num).toDouble(), items = j['items'];
  final String name;
  final double from;
  final int items;
}

class PriceList {
  PriceList.fromJson(Json j)
    : services = [for (final s in j['services']) ServicePrice.fromJson(s)],
      deals = [for (final d in j['deals']) Deal.fromJson(d)],
      items = [for (final i in j['items']) PriceRow.fromJson(i)];
  final List<ServicePrice> services;
  final List<Deal> deals;
  final List<PriceRow> items;

  /// Items whose name, category or service has every word searched for.
  List<PriceRow> find(String search, {String? service}) {
    final words = search.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return [
      for (final r in items)
        if ((service == null || r.service == service) && words.every((w) => '${r.name} ${r.category} ${r.service}'.toLowerCase().contains(w))) r,
    ];
  }
}

Future<PriceList> loadPrices(Place? at) async => PriceList.fromJson(await api.get('prices${at == null ? '' : '?${at.query}'}'));
