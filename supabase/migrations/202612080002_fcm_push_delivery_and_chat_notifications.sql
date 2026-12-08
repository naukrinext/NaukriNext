-- Align FCM token metadata with the client and create in-app notifications for chat messages.
-- A Supabase Database Webhook on public.notifications INSERT delivers these rows to FCM;
-- webhook credentials are configured out-of-band in Supabase Dashboard / Edge Function secrets.

ALTER TABLE public.user_fcm_tokens
  ADD COLUMN IF NOT EXISTS app_version text,
  ADD COLUMN IF NOT EXISTS last_seen_at timestamptz NOT NULL DEFAULT now();

CREATE INDEX IF NOT EXISTS user_fcm_tokens_last_seen_idx
  ON public.user_fcm_tokens (last_seen_at DESC);

CREATE OR REPLACE FUNCTION private.notify_chat_recipient()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  conv public.conversations%ROWTYPE;
  recipient_id uuid;
  recipient_route text;
  sender_name text;
BEGIN
  SELECT * INTO conv
  FROM public.conversations
  WHERE id = NEW.conversation_id;

  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  IF NEW.sender_id = conv.candidate_id THEN
    recipient_id := conv.recruiter_id;
    recipient_route := '/recruiter/inbox';
  ELSIF NEW.sender_id = conv.recruiter_id OR EXISTS (
    SELECT 1
    FROM public.org_members om
    WHERE om.organization_id = conv.organization_id
      AND om.user_id = NEW.sender_id
      AND om.status = 'active'
  ) THEN
    recipient_id := conv.candidate_id;
    recipient_route := '/seeker/inbox';
  ELSE
    -- Ignore records whose sender is not one of this conversation's participants.
    RETURN NEW;
  END IF;

  IF recipient_id IS NULL OR recipient_id = NEW.sender_id THEN
    RETURN NEW;
  END IF;

  SELECT NULLIF(btrim(full_name), '') INTO sender_name
  FROM public.profiles
  WHERE id = NEW.sender_id;

  INSERT INTO public.notifications (user_id, type, title, body, action_route, payload)
  VALUES (
    recipient_id,
    'chat_message',
    COALESCE(sender_name, 'New message'),
    'You have a new message in NaukriNext.',
    recipient_route,
    jsonb_build_object(
      'conversation_id', conv.id,
      'message_id', NEW.id,
      'message_type', NEW.message_type
    )
  );

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.notify_chat_recipient() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notify_chat_recipient ON public.messages;
CREATE TRIGGER trg_notify_chat_recipient
AFTER INSERT ON public.messages
FOR EACH ROW
EXECUTE FUNCTION private.notify_chat_recipient();
