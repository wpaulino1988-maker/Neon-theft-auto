"""Isolated face-to-face continuity checks. No microphone or model process."""
import unittest
from unittest.mock import Mock, patch

import server


class ContextTests(unittest.TestCase):
    def setUp(self):
        self.req = {"role": "mechanic", "social": {
            "personality": "dry humour", "familiarity": 3, "trust": 2,
            "memories": ["helped with a tyre", "asked about brakes"],
            "scene": "Rain at dusk", "nearby": "Heard a bang",
            "facts": ["Name: Milo", "Likes: old trucks", "Dislikes: coffee"],
        }}

    def turn(self, text, reply="I think it was Sam.", ops=None, source="llama_server"):
        handler = Mock()
        data = {"reply": reply, "intent": "none", "patience_delta": 0, "llm_source": source}
        with patch.object(server, "_tts_backend", object()), patch.object(server, "synthesize_tts", return_value=b"wav"), \
                patch.object(server, "extract", return_value=ops or []), \
                patch.object(server, "_query_llm_unrestricted", return_value=data) as llm:
            server.VoiceHandler._converse(handler, dict(self.req, text_override=text))
        status, result = handler._send_json.call_args.args
        return status, result, llm.call_args.args[0]

    def test_local_context_and_voice(self):
        text = server.build_system_prompt(self.req)
        for cue in ("dry humour", "Rain at dusk", "Heard a bang", "helped with a tyre"):
            self.assertIn(cue, text)
        self.assertNotIn("Milo", text)
        self.assertNotIn("coffee", text)
        self.req["social"]["personality"] = "brief and practical"
        self.assertNotEqual(text, server.build_system_prompt(self.req))

    def test_direct_recall_no_guess(self):
        for question, answer in [("What's my name?", "Milo"), ("What do I like?", "old trucks"),
                                 ("What do I dislike?", "coffee")]:
            status, result, _ = self.turn(question)
            self.assertEqual(status, 200)
            self.assertIn(answer, result["reply"])
        self.req["social"]["facts"] = []
        self.assertNotIn("Sam", self.turn("Do you remember my name?")[1]["reply"])

    def test_forget_and_correct(self):
        self.req["history"] = [{"speaker":"player", "text":"Call me Milo"}]
        for op in ({"op":"forget_name", "value":""}, {"op":"name", "value":"Bill"}):
            _, result, sent = self.turn("Change that", ops=[op])
            self.assertEqual([op], result["memory_ops"])
            self.assertFalse(sent.get("history"))
            self.assertNotIn("Milo", server.build_system_prompt(sent))
            self.assertNotIn("memory_ops", self.turn("Change that", ops=[op], source="mock")[1])

    def test_recognition_is_specific_to_this_character(self):
        _, answer, _ = self.turn("Do you remember me?")
        self.assertIn("Milo", answer["reply"])
        self.assertIn("old trucks", answer["reply"])
        self.req["social"] = {"facts": [], "familiarity": 0}
        self.assertNotIn("Milo", self.turn("Do you remember me?")[1]["reply"])

    def test_public_host_can_recognise_a_returning_caller(self):
        self.req["role"] = "radio_dj"
        _, _, sent = self.turn("Hello again")
        prompt = server.build_system_prompt(sent)
        self.assertIn("returning caller", prompt)
        self.assertNotIn("Milo", prompt)
        self.assertNotIn("tyre", prompt)

    def test_heard_sound_does_not_identify_a_source(self):
        self.req["social"]["nearby"] = "Gunfire nearby. You heard it but did not see who caused it."
        _, answer, _ = self.turn("Did you hear that?", reply="You fired a stray bullet.")
        self.assertNotIn("bullet", answer["reply"])
        self.assertNotIn("You fired", answer["reply"])
        self.assertIn("shot", answer["reply"].lower())

    def test_public_privacy(self):
        self.req["role"] = "radio_dj"
        self.req["history"] = [{"speaker":"player", "text":"Call me Milo"}]
        _, result, sent = self.turn("What's my name?", ops=[{"op":"name", "value":"Milo"}])
        self.assertFalse(result.get("memory_ops"))
        self.assertFalse(sent.get("history"))
        for text in (server.build_system_prompt(sent), server.build_bark_prompt(self.req)):
            self.assertNotIn("Milo", text)
            self.assertNotIn("coffee", text)
            self.assertNotIn("tyre", text)
        with patch.object(server, "query_bark_llm", return_value={"line":"hi"}) as bark, \
                patch.object(server, "synthesize_tts", return_value=b"wav"):
            server._generate_bark_entry(self.req, "af_heart")
            self.assertNotIn("social", bark.call_args.args[0])
            self.assertNotIn("history", bark.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
