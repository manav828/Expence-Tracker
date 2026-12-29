import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface ReminderPayload {
  kind?: 'settlement_reminder';
  group_id: string;
  group_name: string;
  from_member_id: string;
  to_member_id: string;
  recipient_user_id: string;
  from_name: string;
  to_name: string;
  amount: number;
}

interface ExpenseRecipientInput {
  user_id: string;
  share_amount: number;
  is_payer?: boolean;
}

interface ExpenseAddedPayload {
  kind: 'expense_added';
  group_id: string;
  group_name: string;
  expense_id?: string;
  expense_title: string;
  total_amount: number;
  added_by_name?: string;
  recipients: ExpenseRecipientInput[];
}

type NotificationPayload = ReminderPayload | ExpenseAddedPayload;

interface FcmDelivery {
  tokenId: string;
  fcmToken: string;
  title: string;
  body: string;
  data: Record<string, string>;
}

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function jsonResponse(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function formatInr(value: number): string {
  return Number(value).toFixed(2).replace(/\.00$/, '');
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToDer(pem: string): ArrayBuffer {
  const clean = pem
    .replace('-----BEGIN PRIVATE KEY-----', '')
    .replace('-----END PRIVATE KEY-----', '')
    .replace(/\s+/g, '');
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );

  const signingInput = `${header}.${claimSet}`;
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const sig = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(sig))}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenRes.ok) {
    const errText = await tokenRes.text();
    throw new Error(`Google OAuth token exchange failed (${tokenRes.status}): ${errText}`);
  }

  const tokenJson = await tokenRes.json();
  return tokenJson.access_token as string;
}

async function getGroupUserIds(
  adminClient: ReturnType<typeof createClient>,
  groupId: string,
): Promise<Set<string>> {
  const [{ data: memberRows, error: memberErr }, { data: groupRows, error: groupErr }] =
    await Promise.all([
      adminClient
        .from('split_members')
        .select('user_id')
        .eq('group_id', groupId)
        .not('user_id', 'is', null),
      adminClient
        .from('split_groups')
        .select('user_id')
        .eq('id', groupId)
        .not('user_id', 'is', null),
    ]);

  if (memberErr) throw memberErr;
  if (groupErr) throw groupErr;

  const userIds = new Set<string>();
  for (const row of memberRows ?? []) {
    const uid = typeof row.user_id === 'string' ? row.user_id.trim() : '';
    if (uid) userIds.add(uid);
  }
  for (const row of groupRows ?? []) {
    const uid = typeof row.user_id === 'string' ? row.user_id.trim() : '';
    if (uid) userIds.add(uid);
  }
  return userIds;
}

async function deliverFcmNotifications(
  adminClient: ReturnType<typeof createClient>,
  serviceAccount: ServiceAccount,
  deliveries: FcmDelivery[],
): Promise<{ sent: number; totalTokens: number }> {
  if (deliveries.length === 0) {
    return { sent: 0, totalTokens: 0 };
  }

  const accessToken = await getFcmAccessToken(serviceAccount);
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`;

  let sentCount = 0;
  const staleTokenIds: string[] = [];

  for (const delivery of deliveries) {
    const fcmRes = await fetch(fcmUrl, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token: delivery.fcmToken,
          notification: {
            title: delivery.title,
            body: delivery.body,
          },
          data: delivery.data,
          android: {
            priority: 'high',
            notification: {
              channel_id: 'expencircle_push_reminders',
            },
          },
        },
      }),
    });

    if (fcmRes.ok) {
      sentCount++;
    } else {
      const errBody = await fcmRes.text();
      console.error(`FCM send failed for token ${delivery.tokenId}:`, errBody);
      if (errBody.includes('UNREGISTERED') || errBody.includes('NOT_FOUND')) {
        staleTokenIds.push(delivery.tokenId);
      }
    }
  }

  if (staleTokenIds.length > 0) {
    await adminClient.from('user_device_tokens').delete().in('id', staleTokenIds);
  }

  return { sent: sentCount, totalTokens: deliveries.length };
}

async function handleSettlementReminder(
  adminClient: ReturnType<typeof createClient>,
  serviceAccount: ServiceAccount,
  callerUser: { id: string; email?: string; user_metadata?: Record<string, unknown> },
  payload: ReminderPayload,
): Promise<Response> {
  if (!payload.group_id || !payload.recipient_user_id || !payload.amount) {
    return jsonResponse({ error: 'Missing required fields' }, 400);
  }

  const allowedGroupUserIds = await getGroupUserIds(adminClient, payload.group_id);
  if (!allowedGroupUserIds.has(callerUser.id)) {
    return jsonResponse({ error: 'Forbidden: caller is not a member of this group' }, 403);
  }

  const { data: tokenRows, error: tokenErr } = await adminClient
    .from('user_device_tokens')
    .select('id, fcm_token')
    .eq('user_id', payload.recipient_user_id);

  if (tokenErr) throw tokenErr;

  if (!tokenRows || tokenRows.length === 0) {
    return jsonResponse({ sent: 0, reason: 'no_device_tokens' });
  }

  const reminderDate = new Date().toISOString().slice(0, 10);
  let reservedLogId: string | null = null;
  const { data: logRow, error: logErr } = await adminClient
    .from('settlement_reminder_logs')
    .insert({
      group_id: payload.group_id,
      sender_user_id: callerUser.id,
      recipient_user_id: payload.recipient_user_id,
      reminder_date: reminderDate,
    })
    .select('id')
    .maybeSingle();

  if (logErr) {
    if (logErr.code === '23505') {
      return jsonResponse({ sent: 0, reason: 'daily_limit_reached' });
    }
    if (
      logErr.code === '42P01' ||
      logErr.code === 'PGRST205' ||
      logErr.message?.includes('settlement_reminder_logs')
    ) {
      console.warn(
        'settlement_reminder_logs table unavailable; skipping daily cap check:',
        logErr.message,
      );
    } else {
      throw logErr;
    }
  } else if (logRow?.id) {
    reservedLogId = String(logRow.id);
  }

  const formattedAmount = formatInr(payload.amount);
  const fullName = typeof callerUser.user_metadata?.full_name === 'string'
    ? callerUser.user_metadata.full_name.trim()
    : '';
  const senderLabel = payload.to_name === 'You'
    ? (fullName || callerUser.email || 'A group member')
    : payload.to_name;

  const title = `Payment Reminder • ${payload.group_name}`;
  const body = `${senderLabel} reminded you to settle ₹${formattedAmount} in ${payload.group_name}.`;

  const deliveries: FcmDelivery[] = tokenRows.map((row) => ({
    tokenId: String(row.id),
    fcmToken: String(row.fcm_token),
    title,
    body,
    data: {
      type: 'settlement_reminder',
      group_id: payload.group_id,
      group_name: payload.group_name,
      amount: String(payload.amount),
    },
  }));

  let sent = 0;
  let totalTokens = 0;
  try {
    const result = await deliverFcmNotifications(
      adminClient,
      serviceAccount,
      deliveries,
    );
    sent = result.sent;
    totalTokens = result.totalTokens;
  } finally {
    if (sent === 0 && reservedLogId !== null) {
      const { error: cleanupErr } = await adminClient
        .from('settlement_reminder_logs')
        .delete()
        .eq('id', reservedLogId);
      if (cleanupErr) {
        console.warn('Failed to roll back unused reminder reservation:', cleanupErr.message);
      }
    }
  }

  return jsonResponse({
    sent,
    total_tokens: totalTokens,
    ...(sent === 0 ? { reason: 'delivery_failed' } : {}),
  });
}

async function handleExpenseAdded(
  adminClient: ReturnType<typeof createClient>,
  serviceAccount: ServiceAccount,
  callerUser: { id: string; email?: string; user_metadata?: Record<string, unknown> },
  payload: ExpenseAddedPayload,
): Promise<Response> {
  const groupId = typeof payload.group_id === 'string' ? payload.group_id.trim() : '';
  const expenseTitle = typeof payload.expense_title === 'string'
    ? payload.expense_title.trim()
    : '';
  const totalAmount = Number(payload.total_amount);

  if (
    !groupId ||
    !expenseTitle ||
    !Number.isFinite(totalAmount) ||
    totalAmount <= 0 ||
    !Array.isArray(payload.recipients)
  ) {
    return jsonResponse({ error: 'Missing required expense notification fields' }, 400);
  }

  const allowedGroupUserIds = await getGroupUserIds(adminClient, groupId);
  if (!allowedGroupUserIds.has(callerUser.id)) {
    return jsonResponse({ error: 'Forbidden: caller is not a member of this group' }, 403);
  }

  // Deduplicate by user_id, keep only involved group members, and exclude the caller.
  const recipientByUserId = new Map<string, ExpenseRecipientInput>();
  for (const raw of payload.recipients) {
    const uid = typeof raw?.user_id === 'string' ? raw.user_id.trim() : '';
    const shareAmount = Number(raw?.share_amount ?? 0);
    const isPayer = raw?.is_payer === true;
    if (!uid || uid === callerUser.id || !allowedGroupUserIds.has(uid)) {
      continue;
    }
    if ((!Number.isFinite(shareAmount) || shareAmount <= 0) && !isPayer) {
      continue;
    }

    const safeShare = Number.isFinite(shareAmount) && shareAmount > 0 ? shareAmount : 0;
    const existing = recipientByUserId.get(uid);
    if (!existing) {
      recipientByUserId.set(uid, {
        user_id: uid,
        share_amount: safeShare,
        is_payer: isPayer,
      });
    } else {
      existing.share_amount += safeShare;
      existing.is_payer = existing.is_payer || isPayer;
    }
  }

  const targetUserIds = Array.from(recipientByUserId.keys());
  if (targetUserIds.length === 0) {
    return jsonResponse({ sent: 0, reason: 'no_recipients' });
  }

  const { data: tokenRows, error: tokenErr } = await adminClient
    .from('user_device_tokens')
    .select('id, user_id, fcm_token')
    .in('user_id', targetUserIds);

  if (tokenErr) throw tokenErr;

  if (!tokenRows || tokenRows.length === 0) {
    return jsonResponse({ sent: 0, reason: 'no_device_tokens' });
  }

  const groupName = typeof payload.group_name === 'string' && payload.group_name.trim()
    ? payload.group_name.trim()
    : 'your group';
  const fullName = typeof callerUser.user_metadata?.full_name === 'string'
    ? callerUser.user_metadata.full_name.trim()
    : '';
  const actorLabel = (typeof payload.added_by_name === 'string' && payload.added_by_name.trim())
    ? payload.added_by_name.trim()
    : (fullName || callerUser.email || 'Someone');
  const totalLabel = formatInr(totalAmount);

  const deliveries: FcmDelivery[] = [];
  for (const row of tokenRows) {
    const uid = typeof row.user_id === 'string' ? row.user_id.trim() : '';
    const recipient = recipientByUserId.get(uid);
    if (!recipient) continue;

    let body: string;
    if (recipient.share_amount > 0) {
      const shareLabel = formatInr(recipient.share_amount);
      body = recipient.is_payer
        ? `${actorLabel} added "${expenseTitle}" (₹${totalLabel}). You paid and your share is ₹${shareLabel}.`
        : `${actorLabel} added "${expenseTitle}" (₹${totalLabel}). Your share is ₹${shareLabel}.`;
    } else {
      body = `${actorLabel} logged "${expenseTitle}" (₹${totalLabel}) with you as payer.`;
    }

    deliveries.push({
      tokenId: String(row.id),
      fcmToken: String(row.fcm_token),
      title: `New Expense • ${groupName}`,
      body,
      data: {
        type: 'split_expense',
        group_id: groupId,
        group_name: groupName,
        expense_id: typeof payload.expense_id === 'string' ? payload.expense_id : '',
        amount: String(totalAmount),
      },
    });
  }

  const { sent, totalTokens } = await deliverFcmNotifications(
    adminClient,
    serviceAccount,
    deliveries,
  );

  return jsonResponse({
    sent,
    total_tokens: totalTokens,
    recipient_count: targetUserIds.length,
    ...(sent === 0 ? { reason: 'delivery_failed' } : {}),
  });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    const saRaw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');

    if (!supabaseUrl || !supabaseAnonKey || !supabaseServiceKey) {
      return jsonResponse({ error: 'Missing Supabase environment variables' }, 500);
    }

    if (!saRaw) {
      return jsonResponse({ error: 'FIREBASE_SERVICE_ACCOUNT_JSON secret not configured' }, 501);
    }

    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return jsonResponse({ error: 'Unauthorized' }, 401);
    }

    // Verify caller identity using their JWT
    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData.user) {
      return jsonResponse({ error: 'Invalid user token' }, 401);
    }

    const payload = (await req.json()) as NotificationPayload;
    const adminClient = createClient(supabaseUrl, supabaseServiceKey);
    const serviceAccount = JSON.parse(saRaw) as ServiceAccount;
    const kind = payload?.kind ?? 'settlement_reminder';

    if (kind === 'expense_added') {
      return await handleExpenseAdded(
        adminClient,
        serviceAccount,
        userData.user,
        payload as ExpenseAddedPayload,
      );
    }

    return await handleSettlementReminder(
      adminClient,
      serviceAccount,
      userData.user,
      payload as ReminderPayload,
    );
  } catch (err) {
    console.error('send-settlement-reminder error:', err);
    return jsonResponse({ error: String(err) }, 500);
  }
});
