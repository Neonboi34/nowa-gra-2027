import sys
import unittest
from pathlib import Path

from shapely.geometry import LineString

sys.path.insert(0, str(Path(__file__).resolve().parent))
from street_clearance import clear_street_trees


class StreetClearanceTests(unittest.TestCase):
    def test_billboard_checks_rotated_panel_overhang(self):
        billboard = [255.0, 100.0, 1.57079632679, 59]
        under_panel = [255.0, 106.8, 1.4, 0]
        beside_panel = [259.0, 106.8, 1.4, 0]
        self.assertEqual(clear_street_trees([under_panel, beside_panel], [billboard]), [beside_panel])

    def test_stop_sign_lamp_and_custom_blockers_clear_crowns(self):
        props = [[20, 0, 0, 1], [30, 0, 0, 66]]
        stops = [{"pos": [10, 0]}]
        blockers = [LineString([(40, -2), (40, 2)])]
        safe = [50, 0, 2, 0]
        trees = [[10, 3.5, 2, 0], [20, 2.8, 2, 0], [30, 3, 2, 2], [40, 3, 2, 0], safe]
        self.assertEqual(clear_street_trees(trees, props, stops, blockers), [safe])


if __name__ == "__main__":
    unittest.main()
