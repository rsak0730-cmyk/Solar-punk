from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TRACKER = ROOT / "docs" / "FEATURE_PARITY_TRACKER.md"


class FeatureParityTrackerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.text = TRACKER.read_text(encoding="utf-8")
        lines = cls.text.splitlines()
        header_index = next(
            index
            for index, line in enumerate(lines)
            if line.startswith("| Original-game feature / ID |")
        )
        table_lines: list[str] = []
        for line in lines[header_index:]:
            if not line.startswith("|"):
                break
            table_lines.append(line)
        cls.header = [cell.strip() for cell in table_lines[0][1:-1].split("|")]
        cls.separator = [cell.strip() for cell in table_lines[1][1:-1].split("|")]
        cls.rows = [
            [cell.strip() for cell in line[1:-1].split("|")]
            for line in table_lines[2:]
            if re.match(r"^\| \*\*[A-Z0-9-]+ —", line)
        ]

    @staticmethod
    def _feature_id(row: list[str]) -> str:
        match = re.search(r"\*\*([A-Z0-9-]+) —", row[0])
        if not match:
            raise AssertionError(f"Feature row has no ID: {row[0]}")
        return match.group(1)

    def test_tracker_rows_have_required_fields_and_source_column(self) -> None:
        self.assertEqual(
            self.header,
            [
                "Original-game feature / ID",
                "SolarWorld original implementation",
                "Required sub-features",
                "Dependencies",
                "Status",
                "Test and acceptance criteria",
                "Public-source references",
            ],
        )
        self.assertEqual(len(self.separator), 7)
        self.assertEqual(len(self.rows), 51)
        self.assertTrue(all(len(row) == 7 for row in self.rows))
        self.assertTrue(all(row[5].strip() for row in self.rows))

    def test_each_feature_has_a_unique_id_and_valid_source_reference(self) -> None:
        feature_ids = [self._feature_id(row) for row in self.rows]
        self.assertEqual(len(feature_ids), len(set(feature_ids)))
        source_ids = set(re.findall(r"\*\*(R\d+)\*\*", self.text))
        self.assertEqual(source_ids, {f"R{index}" for index in range(1, 9)})
        for row in self.rows:
            references = set(re.findall(r"\bR\d+\b", row[6]))
            self.assertTrue(references or "SW" in row[6], row[0])
            self.assertTrue(references.issubset(source_ids), (row[0], references))

    def test_source_register_records_title_url_scope_and_access_date(self) -> None:
        source_lines = {
            match.group(1): line
            for line in self.text.splitlines()
            if (match := re.match(r"^\| \*\*(R\d+)\*\* \|", line))
        }
        self.assertEqual(set(source_lines), {f"R{index}" for index in range(1, 9)})
        for source_id, line in source_lines.items():
            self.assertRegex(line, r"https://[^ )]+", source_id)
            self.assertIn("accessed 2026-12-14", line, source_id)
            self.assertGreaterEqual(len([cell for cell in line.split("|") if cell.strip()]), 3)
        self.assertIn("version 1.4", source_lines["R3"])
        self.assertIn("2026-12-10", source_lines["R3"])
        self.assertIn("version 1.3.0-304818", source_lines["R4"].lower())
        self.assertIn("beta", source_lines["R6"].lower())
        self.assertIn("alpha-era", source_lines["R8"].lower())

    def test_dependencies_resolve_and_form_an_acyclic_graph(self) -> None:
        adjacency = {
            self._feature_id(row): re.findall(r"\b[A-Z]{1,5}-\d{2}\b", row[3])
            for row in self.rows
        }
        for feature_id, dependencies in adjacency.items():
            self.assertNotIn(feature_id, dependencies, f"{feature_id} depends on itself")
            self.assertTrue(set(dependencies).issubset(adjacency), (feature_id, dependencies))

        visiting: set[str] = set()
        visited: set[str] = set()

        def visit(feature_id: str) -> None:
            self.assertNotIn(feature_id, visiting, f"dependency cycle through {feature_id}")
            if feature_id in visited:
                return
            visiting.add(feature_id)
            for dependency in adjacency[feature_id]:
                visit(dependency)
            visiting.remove(feature_id)
            visited.add(feature_id)

        for feature_id in adjacency:
            visit(feature_id)

    def test_requested_feature_areas_are_present(self) -> None:
        feature_ids = {self._feature_id(row) for row in self.rows}
        required_ids = {
            "BLD-01",
            "BLD-02",
            "BLD-03",
            "INV-01",
            "CRA-01",
            "CRA-02",
            "FAR-01",
            "FOOD-01",
            "ANI-01",
            "ANI-02",
            "ENE-02",
            "ENE-03",
            "ENE-04",
            "AUT-01",
            "AIR-01",
            "AIR-02",
            "WLD-01",
            "WLD-05",
            "NET-02",
            "SUR-01",
            "PRG-01",
            "TRD-01",
            "COL-01",
            "FSH-01",
            "CHAR-01",
        }
        self.assertTrue(required_ids.issubset(feature_ids), required_ids - feature_ids)

    def test_reviewed_release_additions_are_explicitly_tracked(self) -> None:
        by_id = {self._feature_id(row): " ".join(row) for row in self.rows}
        required_phrases = {
            "NET-02": ["crossplay matrix", "invite codes"],
            "COL-01": ["Lost Cargo"],
            "INV-01": ["chest sizes/names", "nightstands/commodes/crates"],
            "CHAR-01": ["character customization"],
            "BLD-03": ["flower patches", "sit on chairs/chair-like furniture"],
            "ENE-02": ["roof-mounted solar panels"],
            "FSH-01": ["Fishing Drone"],
            "TRD-01": ["Cloudsail"],
            "AIR-02": ["passenger seat", "onboard workbench/chests"],
            "CRA-01": ["powered Smart Workbench"],
        }
        for feature_id, phrases in required_phrases.items():
            for phrase in phrases:
                self.assertIn(phrase.lower(), by_id[feature_id].lower(), feature_id)

    def test_procedural_islands_are_not_mislabeled_as_original_parity(self) -> None:
        self.assertIn("handcrafted, not randomly generated", self.text)
        procedural = next(row for row in self.rows if self._feature_id(row) == "WLD-02")
        self.assertIn("SolarWorld-only extension", procedural[0])
        self.assertIn("counterevidence", procedural[6])

    def test_row_by_row_citation_audit_covers_all_51_features(self) -> None:
        audit = self.text.split("## Row-by-row citation audit (2026-12-14)", 1)[1]
        audit = audit.split("## Open source and scope gaps", 1)[0]
        audited_ids = re.findall(r"^\| \*\*([A-Z0-9-]+)\*\* \|", audit, re.MULTILINE)
        tracker_ids = [self._feature_id(row) for row in self.rows]
        self.assertEqual(len(audited_ids), 51)
        self.assertCountEqual(audited_ids, tracker_ids)

    def test_known_source_mismatches_are_not_used_as_primary_support(self) -> None:
        by_id = {self._feature_id(row): row[6] for row in self.rows}
        self.assertEqual(by_id["FOOD-01"], "R7; SW")
        self.assertNotIn("R7", by_id["ENE-02"])
        self.assertNotIn("R7", by_id["ENE-03"])
        self.assertNotIn("R6", by_id["AUT-02"])
        self.assertIn("counterevidence", by_id["WLD-02"])
        self.assertIn("up to 4 players", self.text)
        self.assertIn("with 4 friends", self.text)

    def test_open_scope_gaps_are_explicit(self) -> None:
        self.assertIn("24 Steam achievements", self.text)
        self.assertIn("14 interface languages", self.text)
        self.assertIn("Steam Cloud", self.text)
        self.assertIn("crossplay matrix", self.text.lower())
        self.assertIn("no PvP, raids, base attacks", self.text)
        self.assertIn("non-shared worlds", self.text)

    def test_source_snapshot_and_completion_boundary_are_documented(self) -> None:
        self.assertIn("version 1.4", self.text)
        self.assertIn("2026-12-14", self.text)
        self.assertIn("**No row is currently Complete.**", self.text)
        inventory = next(row for row in self.rows if self._feature_id(row) == "INV-01")
        self.assertIn("In progress", inventory[4])
        self.assertNotIn("Complete", inventory[4])


if __name__ == "__main__":
    unittest.main()
