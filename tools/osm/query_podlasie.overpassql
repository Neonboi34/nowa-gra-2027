[out:json][timeout:180];
(
  way["highway"](52.9886,22.9293,53.2764,23.4083);
  way["railway"~"^(rail|light_rail|narrow_gauge)$"](52.9886,22.9293,53.2764,23.4083);
  way["waterway"~"^(river|canal|stream)$"](52.9886,22.9293,53.2764,23.4083);
  way["natural"~"^(water|wood|wetland)$"](52.9886,22.9293,53.2764,23.4083);
  relation["natural"="water"](52.9886,22.9293,53.2764,23.4083);
  way["landuse"](52.9886,22.9293,53.2764,23.4083);
  node["place"~"^(city|town|village|suburb|hamlet|quarter|neighbourhood)$"](52.9886,22.9293,53.2764,23.4083);
  node["highway"="bus_stop"](52.9886,22.9293,53.2764,23.4083);
  node["railway"~"^(station|halt)$"](52.9886,22.9293,53.2764,23.4083);
);
out body geom;
