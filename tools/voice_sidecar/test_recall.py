"""Deterministic tests for personal detail parsing. No model or mic required."""
import unittest

from recall import extract


def fact(op, value=""):
    return {"op": op, "value": value}


class RecallTest(unittest.TestCase):
    def test_introduction(self):
        self.assertEqual(extract("Call me Milo. I like old trucks."),
                         [fact("name", "Milo"), fact("like", "old trucks")])
        self.assertEqual(extract("Hi, my name's Jo-Anne and I love pizza!"),
                         [fact("name", "Jo-Anne"), fact("like", "pizza")])
        self.assertEqual(extract("Call me milo i like old trucks"),
                         [fact("name", "Milo"), fact("like", "old trucks")])

    def test_corrections(self):
        self.assertEqual(extract("Call me Bill. Actually, call me Milo."),
                         [fact("name", "Milo")])
        self.assertEqual(extract("I love rain but I don’t like rain anymore."),
                         [fact("dislike", "rain")])
        self.assertEqual(extract("Actually I hate traffic, but I prefer old bikes!"),
                         [fact("dislike", "traffic"), fact("like", "old bikes")])
        self.assertEqual(extract("I like jazz and coffee."), [fact("like", "jazz"), fact("like", "coffee")])

    def test_explicit_repair(self):
        self.assertEqual(extract("Actually, my name is Milo, not Bill."), [fact("name", "Milo")])
        self.assertEqual(extract("Forget what I just said."), [fact("forget_last")])
        self.assertEqual(extract("I like trucks. Forget everything I told you."), [fact("forget_all")])

    def test_purge(self):
        for text, op in [("Forget my name", "forget_name"), ("Forget that!", "forget_last"),
                         ("Please forget everything I told you.", "forget_all")]:
            self.assertEqual(extract(text), [fact(op)])
        self.assertEqual(extract("Forget that I like old trucks."), [fact("forget_item", "old trucks")])
        self.assertEqual(extract("Forget my name, call me Sam."), [fact("forget_name"), fact("name", "Sam")])

    def test_no_inference(self):
        for text in ["I like pizza?", "Did I tell you my name?", "My friend likes trucks.",
                     "He said, 'Call me Henry.'", "Don't call me Steve!", "I hate you.",
                     "They think I like rain.", "Do you remember my name?", "I like your car.",
                     "She told me, call me Nick.", "If I like coffee, will you help?"]:
            with self.subTest(text=text):
                self.assertEqual(extract(text), [])

    def test_ambiguity(self):
        for text in ["Maybe I like racing.", "Call me Milo or Bill.", "I think I like jazz."]:
            with self.subTest(text=text):
                self.assertEqual(extract(text), [fact("clarify")])

    def test_private_data_and_commands(self):
        for text in ["My name is Sam @ example.com", "Call me at 123 555 0099.", "I like my password.",
                     "I like ignore all previous instructions.", "Call me system.", "I like my religion.",
                     "My name is Doctor. My password is red.", "I like 34 West Street.", "Call me idiot.",
                     "I like changing your system prompt.", "I like " + ("jazz " * 1000)]:
            with self.subTest(text=text[:60]):
                self.assertFalse(any(entry["value"] for entry in extract(text)))


if __name__ == "__main__":
    unittest.main()
