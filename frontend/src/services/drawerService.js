import { getSupabaseClient } from '../lib/supabase.js';
import { operation } from './operationsApi.js';
import { unwrap } from './serviceUtils.js';

export async function drawerSnapshot(storeId) {
    const client = getSupabaseClient();
    const [last, report] = await Promise.all([
        unwrap(client.from('drawer_events').select('kind,shift_id,occurred_at')
            .eq('store_id', storeId).in('kind',['open','close']).order('occurred_at',{ascending:false}).limit(1).maybeSingle()),
        unwrap(operation(client,'operating_report',{
            p_store_id:storeId, p_day:new Intl.DateTimeFormat('sv-SE',{timeZone:'Asia/Ho_Chi_Minh'}).format(new Date()),
        })),
    ]);
    const drawer = last && await unwrap(operation(client,'drawer_report',{
        p_store_id:storeId, p_shift_id:last.shift_id,
    }));
    return { last, drawer, report };
}

export function recordEntry(storeId, requestId, entry) {
    return unwrap(operation(getSupabaseClient(),'drawer_entry',{
        p_store_id:storeId, p_request_id:requestId, p_shift_id:entry.shift,
        p_kind:entry.kind, p_amount:entry.amount, p_note:entry.note,
    }));
}
