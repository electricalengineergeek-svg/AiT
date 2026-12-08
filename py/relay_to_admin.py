import argparse
import asyncio
import logging
import os

from telegram import Message, Update
from telegram.constants import ParseMode
from telegram.error import BadRequest
from telegram.ext import Application, CommandHandler, ContextTypes, MessageHandler, filters

try:
    from credentials import ADMIN_USER_ID, BOT_TOKEN
except ImportError:
    BOT_TOKEN = os.environ.get("BOT_TOKEN", "")
    _admin_raw = os.environ.get("ADMIN_USER_ID", "0")
    ADMIN_USER_ID = int(_admin_raw) if _admin_raw.isdigit() else 0


logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
logging.getLogger("httpx").setLevel(logging.WARNING)
logger = logging.getLogger(__name__)


def describe_message_type(message: Message) -> str:
    if message.text is not None:
        return "text"

    attachment = message.effective_attachment
    if attachment is None:
        return "service_or_other"
    if isinstance(attachment, list):
        return "photo" if attachment else "empty_attachment"
    return type(attachment).__name__


def describe_error(error: Exception) -> str:
    if isinstance(error, BadRequest):
        return str(error)
    return type(error).__name__


async def start_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not update.effective_user:
        return

    admin_id = context.bot_data["admin_id"]
    if update.effective_user.id == admin_id:
        await update.message.reply_text(
            "Режим переадресації активний. Повідомлення користувачів надходитимуть сюди."
        )
        return

    await update.message.reply_text(
        "Напишіть ваше запитання, і ми передамо його адміністратору."
    )


async def id_command(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    if not update.effective_user:
        return

    await update.message.reply_text(f"Ваш user_id: {update.effective_user.id}")


async def relay_message(update: Update, context: ContextTypes.DEFAULT_TYPE) -> None:
    message = update.effective_message
    user = update.effective_user
    chat = update.effective_chat

    if not message or not user or not chat:
        return

    admin_id = context.bot_data["admin_id"]

    # Do not forward admin's own messages back to admin.
    if user.id == admin_id:
        return

    sender_name = user.full_name or user.first_name or "Користувач"
    username = f"@{user.username}" if user.username else "(немає username)"

    header = (
        "Нове повідомлення боту\n"
        f"Від: {sender_name}\n"
        f"Username: {username}\n"
        f"user_id: {user.id}\n"
        f"chat_id: {chat.id}"
    )

    await context.bot.send_message(
        chat_id=admin_id,
        text=header,
        parse_mode=ParseMode.HTML,
    )

    message_type = describe_message_type(message)
    protected_content = getattr(message, "has_protected_content", None)

    try:
        await context.bot.forward_message(
            chat_id=admin_id,
            from_chat_id=chat.id,
            message_id=message.message_id,
        )
    except Exception as forward_exc:
        forward_error = describe_error(forward_exc)
        logger.warning(
            "Relay forward failed: update_id=%s message_id=%s message_type=%s "
            "has_protected_content=%s error_type=%s error=%s",
            update.update_id,
            message.message_id,
            message_type,
            protected_content,
            type(forward_exc).__name__,
            forward_error,
        )
        try:
            await context.bot.copy_message(
                chat_id=admin_id,
                from_chat_id=chat.id,
                message_id=message.message_id,
            )
        except Exception as copy_exc:
            copy_error = describe_error(copy_exc)
            logger.error(
                "Relay copy failed: update_id=%s message_id=%s message_type=%s "
                "has_protected_content=%s forward_error_type=%s forward_error=%s "
                "copy_error_type=%s copy_error=%s",
                update.update_id,
                message.message_id,
                message_type,
                protected_content,
                type(forward_exc).__name__,
                forward_error,
                type(copy_exc).__name__,
                copy_error,
            )
            message_text = message.text or message.caption or "(повідомлення без тексту)"
            await context.bot.send_message(
                chat_id=admin_id,
                text=(
                    "Не вдалося переслати оригінал повідомлення.\n"
                    f"Тип: {message_type}; захищений вміст: "
                    f"{protected_content if protected_content is not None else 'невідомо'}\n"
                    f"update_id: {update.update_id}; message_id: {message.message_id}\n"
                    f"Помилка пересилання: {forward_error}\n"
                    f"Помилка копіювання: {copy_error}\n\n"
                    f"Текст повідомлення:\n{message_text}"
                ),
            )
            await message.reply_text(
                "Не вдалося автоматично передати оригінал повідомлення. "
                "Адміністратора сповіщено; спробуйте надіслати його іншим способом."
            )
            return

    await message.reply_text("Дякуємо. Ваше повідомлення передано адміністратору.")


async def run_bot(admin_id: int, bot_token: str) -> None:
    application = Application.builder().token(bot_token).build()
    application.bot_data["admin_id"] = admin_id

    application.add_handler(CommandHandler("start", start_command))
    application.add_handler(CommandHandler("id", id_command))
    application.add_handler(
        MessageHandler(filters.ChatType.PRIVATE & ~filters.COMMAND, relay_message)
    )

    logger.info("Relay bot started. Admin user_id=%s", admin_id)
    await application.initialize()
    await application.start()
    await application.updater.start_polling(allowed_updates=Update.ALL_TYPES)

    try:
        await asyncio.Event().wait()
    finally:
        await application.updater.stop()
        await application.stop()
        await application.shutdown()


def resolve_bot_token() -> str:
    # Prefer environment variable in production/container deployments.
    return os.getenv("BOT_TOKEN", BOT_TOKEN)


def resolve_admin_id() -> int:
    admin_id = os.getenv("ADMIN_USER_ID")
    if not admin_id:
        return int(ADMIN_USER_ID)

    try:
        return int(admin_id)
    except ValueError as exc:
        raise SystemExit("ADMIN_USER_ID must be an integer") from exc


def parse_args(default_admin_id: int) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Forward private user messages from bot to admin user."
    )
    parser.add_argument(
        "--admin-id",
        type=int,
        default=default_admin_id,
        help="Telegram user_id of admin who receives forwarded messages",
    )
    return parser.parse_args()


def main() -> None:
    bot_token = resolve_bot_token()
    default_admin_id = resolve_admin_id()
    args = parse_args(default_admin_id)

    if not bot_token or bot_token == "PASTE_YOUR_BOT_TOKEN_HERE":
        raise SystemExit("Set BOT_TOKEN in credentials.py or environment")

    if not args.admin_id:
        raise SystemExit("Set ADMIN_USER_ID in credentials.py or pass --admin-id")

    asyncio.run(run_bot(args.admin_id, bot_token))


if __name__ == "__main__":
    main()
