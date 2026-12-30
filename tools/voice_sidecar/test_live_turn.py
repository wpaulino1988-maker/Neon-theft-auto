"""No models or microphone required."""
import unittest
from unittest.mock import patch, Mock
import server


class LiveTurnTest(unittest.TestCase):
    def test_shop_refusal_cannot_award_a_discount(self):
        decision = {"reply": "I'm not buying your cheap tricks.", "intent": "discount", "patience_delta": 0}
        with patch.object(server, "_query_llm_unrestricted", return_value=decision):
            result = server.query_llm({"archetype": "store_clerk", "allowed_intents": ["none", "discount"]}, "Any discount?")
        self.assertEqual(result["intent"], "none")

    def test_affirmative_discount_remains_available(self):
        decision = {"reply": "Deal, fifteen percent off.", "intent": "discount", "patience_delta": 0}
        with patch.object(server, "_query_llm_unrestricted", return_value=decision):
            result = server.query_llm({"archetype": "store_clerk", "allowed_intents": ["none", "discount"]}, "Any discount?")
        self.assertEqual(result["intent"], "discount")

    def test_friendly_caller_cannot_trigger_hang_up(self):
        decision = {"reply": "Goodbye.", "intent": "hang_up", "patience_delta": -1}
        with patch.object(server, "_query_llm_unrestricted", return_value=decision):
            req = {"role": "radio_dj", "allowed_intents": ["none", "hype", "drop_tip", "hang_up"]}
            result = server.query_llm(req, "What is happening downtown today?")
        self.assertEqual(result["intent"], "hype")
        self.assertNotEqual(result["reply"], "Goodbye.")

    def test_calm_opening_questions_cannot_punish_player(self):
        for role, action in [("store_clerk", "kick_out"), ("mechanic", "alarm"), ("cop", "escalate")]:
            req = {"archetype": role, "allowed_intents": ["none", "warn", action], "patience": 3}
            decision = {"reply": "Wait.", "intent": action, "patience_delta": -2}
            with patch.object(server, "_query_llm_unrestricted", return_value=decision):
                result = server.query_llm(req, "Can you tell me more?")
            self.assertEqual(result["intent"], "none")
            self.assertEqual(result["patience_delta"], 0)

    def test_unheard_audio_never_creates_an_intent(self):
        handler = Mock()
        with patch.object(server, "transcribe_wav", return_value=""), patch.object(server, "query_llm") as model:
            server.VoiceHandler._converse(handler, {"audio_wav_base64": "AA=="})
        model.assert_not_called()
        self.assertEqual(handler._send_json.call_args.args[0], 422)

    def test_offline_model_cannot_apply_mock_intents(self):
        handler = Mock()
        with patch.object(server, "is_llm_ready", return_value=False):
            server.VoiceHandler._converse(handler, {"text_override": "Can I pay you?", "role": "police"})
        self.assertEqual(handler._send_json.call_args.args[0], 503)


if __name__ == "__main__":
    unittest.main()
