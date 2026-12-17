// Enable only after the authenticated Edge function passes staging checks.
export async function operation(client, name, params) {
    if (import.meta.env?.VITE_BIN_EDGE_OPERATIONS !== 'true') return client.rpc(name, params);
    const { data, error } = await client.functions.invoke('store-api/operations/' + name, { body: params });
    if (error) {
        const payload = await error.context?.json?.().catch(() => null);
        return { error: payload?.error || error };
    }
    if (!data?.success) return { error: data?.error || new Error('Không nhận được xác nhận.') };
    return { data: data.data };
}
