!(import! &self ./channels/telegram_control.metta)
!(tc:changes)
!(par (tc:listen "") (tc:serve))
