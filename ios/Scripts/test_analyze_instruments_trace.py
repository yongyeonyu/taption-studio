import importlib.util
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


MODULE_PATH = Path(__file__).with_name("analyze_instruments_trace.py")
SPEC = importlib.util.spec_from_file_location("analyze_instruments_trace", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(MODULE)


class AnalyzeInstrumentsTraceTests(unittest.TestCase):
    def write(self, root: Path, name: str, body: str) -> Path:
        path = root / name
        path.write_text(body, encoding="utf-8")
        return path

    def test_time_profile_resolves_refs_and_classifies_taption_samples(self) -> None:
        with TemporaryDirectory() as directory:
            path = self.write(
                Path(directory),
                "profile.xml",
                """<trace-query-result><node><row>
                <thread id="t1" fmt="Main Thread (0x1) (Taption, pid: 7)"/>
                <process id="p1" fmt="Taption (7)"/><core id="c1" fmt="CPU 4 (P Core)"/>
                <weight id="w1">100000</weight><tagged-backtrace><backtrace>
                <frame name="body"><binary name="SwiftUICore"/></frame>
                </backtrace></tagged-backtrace></row><row>
                <thread ref="t1"/><process ref="p1"/><core ref="c1"/><weight ref="w1"/>
                <tagged-backtrace><backtrace><frame name="decode"><binary name="VideoToolbox"/></frame></backtrace></tagged-backtrace>
                </row></node></trace-query-result>""",
            )
            result = MODULE.summarize_time_profile(path, "Taption", 1.0)
            self.assertEqual(result["sample_count"], 2)
            self.assertEqual(result["main_thread_sample_count"], 2)
            self.assertEqual(result["core_samples"]["performance"], 2)
            self.assertEqual(result["stack_category_samples"]["swiftui_layout"], 1)
            self.assertEqual(result["stack_category_samples"]["media_decode"], 1)
            self.assertAlmostEqual(result["sampled_cpu_percent"], 0.02)

    def test_event_table_filters_other_process_rows(self) -> None:
        with TemporaryDirectory() as directory:
            path = self.write(
                Path(directory),
                "events.xml",
                """<trace-query-result><node><row><process id="p1" fmt="Taption (7)"/><duration>3000000</duration></row>
                <row><process fmt="Other (8)"/><duration>9000000</duration></row></node></trace-query-result>""",
            )
            result = MODULE.summarize_event_table(path, "Taption")
            self.assertEqual(result["count"], 1)
            self.assertEqual(result["duration_total_ms"], 3.0)
            self.assertEqual(result["duration_max_ms"], 3.0)

    def test_process_match_is_case_insensitive_for_attach_traces(self) -> None:
        element = MODULE.ET.fromstring('<row><process fmt="taption (7)"/></row>')
        self.assertTrue(MODULE.process_matches(element, {}, "Taption"))


if __name__ == "__main__":
    unittest.main()
