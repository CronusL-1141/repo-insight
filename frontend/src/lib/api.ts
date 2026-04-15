import axios, { type AxiosInstance } from 'axios';
import type {
  AnalyzeRequest,
  AnalyzeResponse,
  JobProgressResponse,
  ReportJsonResponse,
} from '@/types/contracts';

const BASE_URL =
  (import.meta.env.VITE_API_BASE_URL as string | undefined) ?? '/api';

function createClient(): AxiosInstance {
  const client = axios.create({
    baseURL: BASE_URL,
    timeout: 30_000,
    headers: {
      'Content-Type': 'application/json',
    },
  });

  client.interceptors.request.use((config) => {
    config.headers.set('X-Request-Id', crypto.randomUUID());
    return config;
  });

  return client;
}

export const apiClient = createClient();

export async function startAnalysis(
  payload: AnalyzeRequest,
): Promise<AnalyzeResponse> {
  const { data } = await apiClient.post<AnalyzeResponse>('/analyze', payload);
  return data;
}

export async function fetchReportJson(
  jobId: string,
): Promise<ReportJsonResponse | JobProgressResponse> {
  const { data } = await apiClient.get<
    ReportJsonResponse | JobProgressResponse
  >(`/report/${jobId}`, { params: { format: 'json' } });
  return data;
}

export async function fetchReportHtml(jobId: string): Promise<string> {
  const { data } = await apiClient.get<string>(`/report/${jobId}`, {
    params: { format: 'html' },
    responseType: 'text',
    transformResponse: [(raw) => raw],
  });
  return data;
}

export function buildWsUrl(wsPath: string): string {
  if (/^wss?:\/\//i.test(wsPath)) return wsPath;
  const proto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
  const host = window.location.host;
  const path = wsPath.startsWith('/') ? wsPath : `/${wsPath}`;
  return `${proto}//${host}${path}`;
}
