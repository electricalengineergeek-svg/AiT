import logging
import sys
import unittest
from types import ModuleType, SimpleNamespace
from unittest.mock import AsyncMock

credentials_stub = ModuleType("credentials")
credentials_stub.ADMIN_USER_ID = 0
credentials_stub.BOT_TOKEN = ""
sys.modules["credentials"] = credentials_stub

import relay_to_admin


class DescribeMessageTypeTests(unittest.TestCase):
    def test_text_message(self):
        message = SimpleNamespace(text="private text", effective_attachment=None)

        self.assertEqual(relay_to_admin.describe_message_type(message), "text")

    def test_photo_message(self):
        class PhotoSize:
            pass

        message = SimpleNamespace(text=None, effective_attachment=[PhotoSize()])

        self.assertEqual(relay_to_admin.describe_message_type(message), "photo")

    def test_message_without_text_or_attachment(self):
        message = SimpleNamespace(text=None, effective_attachment=None)

        self.assertEqual(
            relay_to_admin.describe_message_type(message),
            "service_or_other",
        )


class DescribeErrorTests(unittest.TestCase):
    def test_bad_request_keeps_telegram_reason(self):
        error = relay_to_admin.BadRequest("The message can't be copied")

        self.assertEqual(
            relay_to_admin.describe_error(error),
            "The message can't be copied",
        )

    def test_other_errors_only_include_the_error_type(self):
        error = RuntimeError("sensitive detail")

        self.assertEqual(relay_to_admin.describe_error(error), "RuntimeError")


class LoggerConfigurationTests(unittest.TestCase):
    def test_httpx_info_logs_are_disabled(self):
        self.assertEqual(logging.getLogger("httpx").level, logging.WARNING)


class RelayMessageTests(unittest.IsolatedAsyncioTestCase):
    async def test_failed_forward_and_copy_report_failure_to_user(self):
        message = SimpleNamespace(
            text=None,
            caption=None,
            effective_attachment=None,
            has_protected_content=True,
            message_id=321,
            reply_text=AsyncMock(),
        )
        user = SimpleNamespace(
            id=123,
            full_name="Test User",
            first_name="Test",
            username=None,
        )
        chat = SimpleNamespace(id=123)
        update = SimpleNamespace(
            effective_message=message,
            effective_user=user,
            effective_chat=chat,
            update_id=456,
        )
        bot = SimpleNamespace(
            send_message=AsyncMock(),
            forward_message=AsyncMock(
                side_effect=relay_to_admin.BadRequest("The message can't be forwarded")
            ),
            copy_message=AsyncMock(
                side_effect=relay_to_admin.BadRequest("The message can't be copied")
            ),
        )
        context = SimpleNamespace(bot_data={"admin_id": 789}, bot=bot)

        await relay_to_admin.relay_message(update, context)

        bot.copy_message.assert_awaited_once()
        admin_notice = bot.send_message.await_args_list[1].kwargs["text"]
        self.assertIn("The message can't be forwarded", admin_notice)
        self.assertIn("The message can't be copied", admin_notice)
        self.assertIn("захищений вміст: True", admin_notice)
        user_notice = message.reply_text.await_args.args[0]
        self.assertIn("Не вдалося автоматично передати", user_notice)
        self.assertNotIn("Дякуємо", user_notice)


if __name__ == "__main__":
    unittest.main()
