import * as https from 'https';
import * as http from 'http';
import { IncomingMessage } from 'http';
import { URL } from 'url';

export class ApiClient {
  private baseUrl: string;

  constructor(baseUrl: string) {
    this.baseUrl = baseUrl;
  }

  async get<T>(path: string, headers?: Record<string, string>): Promise<T> {
    return this.request<T>('GET', path, undefined, headers);
  }

  async post<T>(path: string, data: any, headers?: Record<string, string>): Promise<T> {
    return this.request<T>('POST', path, data, headers);
  }

  async put<T>(path: string, data: any, headers?: Record<string, string>): Promise<T> {
    return this.request<T>('PUT', path, data, headers);
  }

  async delete<T>(path: string, headers?: Record<string, string>): Promise<T> {
    return this.request<T>('DELETE', path, undefined, headers);
  }

  private async request<T>(
    method: string, 
    path: string, 
    data?: any, 
    customHeaders?: Record<string, string>
  ): Promise<T> {
    return new Promise<T>((resolve, reject) => {
      const fullUrl = this.baseUrl + (path.startsWith('/') ? path : `/${path}`);
      const url = new URL(fullUrl);
      
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        ...customHeaders
      };
      
      const options = {
        method,
        hostname: url.hostname,
        port: url.port || (url.protocol === 'https:' ? 443 : 80),
        path: url.pathname + url.search,
        headers
      };

      console.log('Request URL:', fullUrl);
      
      const requestModule = url.protocol === 'https:' ? https : http;
      
      const req = requestModule.request(options, (res: IncomingMessage) => {
        let responseData = '';
        
        res.on('data', (chunk) => {
          responseData += chunk;
        });
        
        res.on('end', () => {
          if (res.statusCode && res.statusCode >= 200 && res.statusCode < 300) {
            const parsedData = responseData ? JSON.parse(responseData) : {};
            resolve(parsedData as T);
          } else {
            const error = new Error(`Request failed with status code ${res.statusCode}: ${responseData}`);
            (error as any).statusCode = res.statusCode;
            reject(error);
          }
        });
      });
      
      req.on('error', reject);
      
      if (data) {
        req.write(JSON.stringify(data));
      }
      
      req.end();
    });
  }
}
