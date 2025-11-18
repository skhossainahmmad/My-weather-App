import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  final _searchController = TextEditingController(text: "Dhaka");
  bool _loading = false;
  String? _error;
  String? _resolvedCity;

  // current
  double? _tempC;
  double? _windKph;
  int? _wCode;
  String? _wText;

  // hourly + daily
  List<_Hourly> _hourlies = [];
  List<_Daily> _dailies = [];

  // ----------------- GEO API -----------------
  Future<({String? city, double? lat, double? lon})> geoLocation(String city) async {
    try {
      final url = Uri.parse(
        "https://geocoding-api.open-meteo.com/v1/search?name=$city&count=1&format=json",
      );
      final response = await get(url);

      if (response.statusCode != 200) throw Exception("Geocoding failed");
      final decoded = jsonDecode(response.body);

      final results = decoded["results"] ?? [];
      if (results.isEmpty) throw Exception("City not found");

      final m = results.first;
      final name = "${m['name']}, ${m['country']}";

      return (
      city: name,
      lat: (m["latitude"] as num).toDouble(),
      lon: (m["longitude"] as num).toDouble(),
      );
    } catch (e) {
      throw Exception(e.toString());
    }
  }

  String formatHour(DateTime t) {
    // If it's midnight (00:00), show "Now"
    if (t.hour == 0) return "Now";

    int hour = t.hour;
    String period = hour >= 12 ? "PM" : "AM";

    int hour12 = hour % 12;
    if (hour12 == 0) hour12 = 12;

    return "$hour12:00 $period";
  }

  // ----------------- WEATHER API -----------------
  Future<void> _fetch(String city) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final geo = await geoLocation(city);

      final url = Uri.parse(
        "https://api.open-meteo.com/v1/forecast"
            "?latitude=${geo.lat}&longitude=${geo.lon}"
            "&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset"
            "&hourly=temperature_2m,weather_code,wind_speed_10m"
            "&current=temperature_2m,weather_code,wind_speed_10m"
            "&timezone=auto",
      );

      final response = await get(url);
      if (response.statusCode != 200) throw Exception("Weather fetch failed");

      final decoded = jsonDecode(response.body);

      // Current
      final current = decoded["current"];
      final tempC = (current["temperature_2m"] as num).toDouble();
      final wind = (current["wind_speed_10m"] as num).toDouble();
      final code = (current["weather_code"] as num).toInt();

      // Hourly
      final h = decoded["hourly"];
      final times = List<String>.from(h["time"]);
      final temps = List<num>.from(h["temperature_2m"]);
      final codes = List<num>.from(h["weather_code"]);

      final hourlyList = <_Hourly>[];
      for (int i = 0; i < 24; i++) {
        hourlyList.add(
          _Hourly(
            DateTime.parse(times[i]),
            temps[i].toDouble(),
            codes[i].toInt(),
          ),
        );
      }

      // Daily
      final d = decoded["daily"];
      final dTimes = List<String>.from(d["time"]);
      final maxes = List<num>.from(d["temperature_2m_max"]);
      final mins = List<num>.from(d["temperature_2m_min"]);

      final dailyList = <_Daily>[];
      for (int i = 0; i < dTimes.length; i++) {
        dailyList.add(
          _Daily(
            DateTime.parse(dTimes[i]),
            mins[i].toDouble(),
            maxes[i].toDouble(),
          ),
        );
      }

      setState(() {
        _resolvedCity = geo.city;

        _tempC = tempC;
        _windKph = wind;
        _wCode = code;
        _wText = codeToText(code);

        _hourlies = hourlyList;
        _dailies = dailyList;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  // WEATHER TEXT
  String codeToText(int? c) {
    if (c == null) return "--";
    if (c == 0) return "Clear Sky";
    if ([1, 2, 3].contains(c)) return "Mainly Clear";
    if ([45, 48].contains(c)) return "Fog";
    if ([51, 53, 55, 56, 57].contains(c)) return "Drizzle";
    if ([61, 63, 65, 66, 67].contains(c)) return "Rain";
    if ([71, 73, 75, 77].contains(c)) return "Snow";
    if ([80, 81, 82].contains(c)) return "Rain Showers";
    if ([85, 86].contains(c)) return "Snow Showers";
    if (c == 95) return "Thunderstorm";
    if (c == 96) return "Hail";
    if (c == 99) return "Heavy Storm";
    return "Cloudy";
  }

  IconData _codeToIcon(int? c) {
    if (c == 0) return Icons.sunny;
    if ([1, 2, 3].contains(c)) return Icons.cloud;
    if ([45, 48].contains(c)) return Icons.foggy;
    if ([51, 53, 55, 56, 57].contains(c)) return Icons.grain;
    if ([61, 63, 65, 66, 67].contains(c)) return Icons.water_drop;
    if ([71, 73, 75, 77].contains(c)) return Icons.ac_unit;
    if ([80, 81, 82].contains(c)) return Icons.cloudy_snowing;
    if ([85, 86].contains(c)) return Icons.snowing;
    if (c == 95) return Icons.thunderstorm;
    if (c == 96) return Icons.hail;
    if (c == 99) return Icons.storm_sharp;
    return Icons.cloud;
  }

  String formatToAmPm(String time24) {
    // time24 example: "00:00"
    int hour = int.parse(time24.split(":")[0]);
    int minute = int.parse(time24.split(":")[1]);

    String period = hour >= 12 ? "PM" : "AM";
    int hour12 = hour % 12;
    if (hour12 == 0) hour12 = 12;

    return "$hour12:${minute.toString().padLeft(2, '0')} $period";
  }

  String _monthName(int m) {
    const names = [
      "Jan","Feb","Mar","Apr","May","Jun",
      "Jul","Aug","Sep","Oct","Nov","Dec"
    ];
    return names[m - 1];
  }


  @override
  void initState() {
    super.initState();
    _fetch("Dhaka");
  }

  // ------------------- UI SECTION ----------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.blue, Colors.blueAccent, Colors.white70],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: ListView(
          children: [
            // SEARCH
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onSubmitted: (v) => _fetch(v),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Enter city",
                      labelStyle: const TextStyle(color: Colors.white),
                      border: OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Colors.white.withOpacity(0.5),
                        ),
                      ),

                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.white),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _loading ? null : () => _fetch(_searchController.text),
                  child: const Text("Go"),
                ),
              ],
            ),

            const SizedBox(height:20),

            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),

            const SizedBox(height: 20),

            // LOCATION
            Center(
              child: Text(
                _resolvedCity ?? "Bangladesh",
                style: const TextStyle(
                    fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),

            const SizedBox(height: 10),

            if (_tempC != null)
              Column(
                children: [
                  Text(
                    "${_tempC!.toStringAsFixed(1)}°C",
                    style: const TextStyle(
                      fontSize: 60,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _wText!,
                    style: const TextStyle(
                      fontSize: 22,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 8),
            Text(
              textAlign: TextAlign.center,
              "H: ${_dailies.first.tMax.toStringAsFixed(0)}°C    L: ${_dailies.first.tMin.toStringAsFixed(0)}°C",
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),

            const SizedBox(height: 20),

            // HOURLY FORECAST
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Hourly Forecast",
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 120,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _hourlies.length,
                        itemBuilder: (context, index) {
                          final h = _hourlies[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Column(
                              children: [
                                Text(formatHour(h.t)),
                                const SizedBox(height: 6),
                                Icon(_codeToIcon(h.code)),
                                const SizedBox(height: 6),
                                Text("${h.temp.toStringAsFixed(0)}°C"),
                              ],
                            ),
                          );
                        },
                      ),
                    )
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // DAILY FORECAST
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("10-Day Forecast",
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),

                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _dailies.length,
                      itemBuilder: (context, index) {
                        final d = _dailies[index];
                        final formattedDate =
                            "${d.date.day.toString().padLeft(2, '0')} ${_monthName(d.date.month)}";

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                  width: 80,
                                  child: Text(
                                    "${formattedDate}",
                                    style: const TextStyle(fontSize: 16),
                                  )),
                              const SizedBox(width: 20),
                              const Icon(Icons.sunny),
                              const SizedBox(width: 20),
                              Expanded(
                                child: LinearProgressIndicator(
                                  backgroundColor: Colors.grey,
                                  color: Colors.blue,
                                  borderRadius: BorderRadius.circular(10),
                                  value: d.tMax / 100,
                                  minHeight: 7,
                                ),
                              ),
                              const SizedBox(width: 20),
                              Text("${d.tMax.toStringAsFixed(0)}°"),
                              const SizedBox(width: 12),
                              Text("${d.tMin.toStringAsFixed(0)}°"),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hourly {
  final DateTime t;
  final double temp;
  final int code;

  _Hourly(this.t, this.temp, this.code);
}

class _Daily {
  final DateTime date;
  final double tMin, tMax;

  _Daily(this.date, this.tMin, this.tMax);
}
