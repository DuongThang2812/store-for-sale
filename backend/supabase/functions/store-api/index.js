import { ApplicationError, ERROR_MESSAGES } from '../_shared/applicationErrors.js';
import { mapStoreDto } from './mapper.js';

async function loadSupabaseFactory() {
  if (typeof Deno !== 'undefined') {
    const mod = await import('npm:@supabase/supabase-js@2');
    return mod.createClient;
  }
  const mod = await import('@supabase/supabase-js');
  return mod.createClient;
}

const operations = new Set([
  'create_sale_reviewed', 'receive_stock', 'record_debt_payment', 'adjust_stock',
  'record_inventory_count_reviewed', 'transaction_status', 'supplier_entry', 'operating_report', 'assign_barcode', 'set_batch_expiry', 'drawer_entry', 'drawer_report'
]);

const url = globalThis.Deno?.env.get('SUPABASE_URL') || globalThis.process?.env?.SUPABASE_URL;
const publicKey = (typeof Deno !== 'undefined' ? (Deno?.env?.get('SUPABASE_PUBLISHABLE_KEY') || Deno?.env?.get('SUPABASE_ANON_KEY')) : null) || globalThis.process?.env?.SUPABASE_ANON_KEY;

export function createStoreApiHandler({
  supabaseUrl = url,
  supabaseKey = publicKey,
  allowedOrigins = (globalThis.Deno?.env.get('STORE_ALLOWED_ORIGINS') ||
    'https://tap-hoa-bin.pages.dev,http://localhost:5173,http://127.0.0.1:5173').split(',').map(value => value.trim()),
  authClientProvider,
  dbClientProvider,
} = {}) {
  let factoryPromise = null;
  const getClientFactory = () => {
    if (!factoryPromise) factoryPromise = loadSupabaseFactory();
    return factoryPromise;
  };

  const getAuthClient = async () => {
    if (authClientProvider) return authClientProvider();
    const create = await getClientFactory();
    return create(supabaseUrl, supabaseKey, { auth: { persistSession: false, autoRefreshToken: false } });
  };

  const getDbClient = async (token) => {
    if (dbClientProvider) return dbClientProvider(token);
    const create = await getClientFactory();
    return create(supabaseUrl, supabaseKey, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false, autoRefreshToken: false } });
  };

  return async function handleRequest(request) {
    const startedAt = performance.now();
    const supplied = request.headers.get('x-correlation-id');
    const correlationId = /^[a-f0-9-]{36}$/i.test(supplied || '') ? supplied : crypto.randomUUID();
    const origin = request.headers.get('origin');
    if (origin && !allowedOrigins.includes(origin)) return new Response(null, { status: 403 });

    const corsHeaders = {
      ...(origin ? { 'access-control-allow-origin': origin } : {}),
      'access-control-allow-headers': 'authorization, x-client-info, apikey, content-type, x-correlation-id, idempotency-key',
      'access-control-allow-methods': 'GET, POST, OPTIONS',
      'access-control-expose-headers': 'x-correlation-id',
      'vary': 'Origin',
      'x-correlation-id': correlationId,
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    };

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    const jsonResponse = (body, status = 200) => {
      if (typeof Deno !== 'undefined') {
        console.info(JSON.stringify({ event: 'store-api', status, requestId: correlationId,
          durationMs: Math.round(performance.now() - startedAt) }));
      }
      return new Response(JSON.stringify(body), { status, headers: corsHeaders });
    };

    const errorResponse = (code, status = 400, details = null) => {
      const message = ERROR_MESSAGES[code] || 'Yêu cầu chưa thực hiện được.';
      return jsonResponse({
        success: false,
        error: { code, message, details },
        requestId: correlationId,
      }, status);
    };

    try {
      // 1. Verify Authorization Bearer token
      const authHeader = request.headers.get('authorization') || '';
      if (!/^Bearer\s+[^\s]+$/i.test(authHeader)) {
        return errorResponse('SESSION_EXPIRED', 401);
      }
      const token = authHeader.replace(/^Bearer\s+/i, '').trim();

      const authClient = await getAuthClient();
      const { data: userData, error: userError } = await authClient.auth.getUser(token);
      if (userError || !userData?.user?.id) {
        return errorResponse('SESSION_EXPIRED', 401);
      }
      const userId = userData.user.id;

      // 2. Route handling
      const reqUrl = new URL(request.url);
      const pathname = reqUrl.pathname.replace(/^(?:\/functions\/v1)?\/store-api/, '').replace(/\/api\/v1/, '') || '/';

      if (request.method === 'GET' && (pathname === '/stores' || pathname === '/' || pathname === '')) {
        const db = await getDbClient(token);

        // 3. Ensure user account is active
        const { data: profile, error: profileErr } = await db
          .from('profiles')
          .select('id,account_status,display_name')
          .eq('id', userId)
          .maybeSingle();

        if (profileErr) {
          return errorResponse('CONNECTION_FAILED', 503);
        }
        if (!profile || profile.account_status !== 'active') {
          return errorResponse('FORBIDDEN', 403);
        }

        // 4. Query stores strictly by verified user ID (cannot spoof another user)
        const membershipFields = 'store_id,user_id,role,is_active,can_sell,can_receive_stock,can_manage_debt,permission_version,created_at,stores!inner(id,name,business_type,timezone,currency,status,contact_phone,address,settings_version,created_by,created_at,updated_at)';
        const { data: rows, error: storeErr } = await db
          .from('store_members')
          .select(membershipFields)
          .eq('user_id', userId)
          .eq('is_active', true)
          .order('created_at');

        if (storeErr) {
          return errorResponse('CONNECTION_FAILED', 503);
        }

        const flatRows = (rows || []).map(row => ({
          id: row.stores.id,
          name: row.stores.name,
          businessType: row.stores.business_type,
          timezone: row.stores.timezone,
          currency: row.stores.currency,
          status: row.stores.status,
          role: row.role,
          canSell: row.role === 'owner' || row.can_sell,
          canReceiveStock: row.role === 'owner' || row.can_receive_stock,
          canManageDebt: row.role === 'owner' || row.can_manage_debt,
          permissionVersion: row.permission_version,
          contactPhone: row.stores.contact_phone,
          address: row.stores.address,
          settingsVersion: row.stores.settings_version,
          createdBy: row.stores.created_by,
          createdAt: row.stores.created_at,
          updatedAt: row.stores.updated_at,
        }));

        const result = flatRows.map(mapStoreDto);
        return jsonResponse({
          success: true,
          data: result,
          requestId: correlationId,
        }, 200);
      }

      const operation = /^\/operations\/([a-z_]+)$/.exec(pathname)?.[1];
      if (request.method === 'POST' && (operations.has(operation) || pathname === '/stores' || pathname === '/' || pathname === '')) {
        const db = await getDbClient(token);

        // Ensure user account is active
        const { data: profile, error: profileErr } = await db
          .from('profiles')
          .select('id,account_status')
          .eq('id', userId)
          .maybeSingle();

        if (profileErr) return errorResponse('CONNECTION_FAILED', 503);
        if (!profile || profile.account_status !== 'active') return errorResponse('FORBIDDEN', 403);

        let body = {};
        try {
          const reader = request.body.getReader();
          const bytes = new Uint8Array(operation ? 262144 : 4096);
          let size = 0;
          while (true) {
            const { done, value } = await reader.read();
            if (done) break;
            if (size + value.length > bytes.length) {
              await reader.cancel();
              return errorResponse('VALIDATION_FAILED', 413);
            }
            bytes.set(value, size);
            size += value.length;
          }
          body = JSON.parse(new TextDecoder().decode(bytes.subarray(0, size)));
          if (!operation && typeof body?.name !== 'string') return errorResponse('VALIDATION_FAILED', 400);
        } catch (_) {
          return errorResponse('VALIDATION_FAILED', 400);
        }

        if (operation) {
          if (!body || typeof body.p_store_id !== 'string' || Array.isArray(body)) {
            return errorResponse('VALIDATION_FAILED', 400);
          }
          const { data, error } = await db.rpc(operation, body);
          if (error) {
            if (error.code === '42501') return errorResponse('FORBIDDEN', 403);
            if (/^(22|23|P0001)/.test(error.code)) return errorResponse('VALIDATION_FAILED', 400);
            return errorResponse('CONNECTION_FAILED', 503);
          }
          return jsonResponse({ success: true, data, requestId: correlationId });
        }

        const name = (body.name || '').trim();
        const businessType = body.businessType || 'grocery';

        if (!name || name.length > 120) {
          return errorResponse('VALIDATION_FAILED', 400);
        }

        if (!['grocery', 'fruit_shop'].includes(businessType)) {
          return errorResponse('VALIDATION_FAILED', 400);
        }

        const { data: storeId, error: createErr } = await db.rpc('create_store', {
          p_name: name,
          p_business_type: businessType,
        });

        if (createErr) {
          if (createErr.code === 'PT429') return errorResponse('RATE_LIMITED', 429);
          return errorResponse('INTERNAL_ERROR', 500);
        }

        return jsonResponse({
          success: true,
          data: { storeId, id: storeId },
          requestId: correlationId,
        }, 201);
      }

      return errorResponse('NOT_FOUND', 404);
    } catch (err) {
      if (err instanceof ApplicationError) {
        return errorResponse(err.applicationCode, err.status || 500);
      }
      return errorResponse('REQUEST_FAILED', 500);
    }
  };
}

// In Deno runtime (Supabase Edge Function environment)
if (typeof Deno !== 'undefined' && Deno?.serve) {
  Deno.serve(createStoreApiHandler());
}
