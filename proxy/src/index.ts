import { OpenApiEvent, OpenApiResponse } from './types';
import { ApiClient } from './api-client';
import { retrieveAndDecryptUserToken, decryptToken } from './encryption';

const API_HOST = process.env.API_HOST || 'example.com';
const API_BASE_PATH = process.env.API_BASE_PATH || '/api';

function convertValueType(key: string, value: any): any {
  if (value === null || value === undefined) {
    return value;
  }

  if (typeof value === 'string') {
    if (value.toLowerCase() === 'true') return true;
    if (value.toLowerCase() === 'false') return false;
    
    if (/^-?\d+(\.\d+)?$/.test(value)) {
      const numValue = Number(value);
      if (!isNaN(numValue)) return numValue;
    }
  }
  
  return value;
}

function transformParameters(params: any): any {
  if (!params?.content?.['application/json']?.properties) {
    return params;
  }

  const properties = params.content['application/json'].properties;
  const transformedParams: Record<string, any> = {};
  
  for (const prop of properties) {
    if (prop.name && prop.value !== undefined) {
      transformedParams[prop.name] = convertValueType(prop.name, prop.value);
    }
  }
  
  return transformedParams;
}

function processPathParameters(apiPath: string, parameters: any[]): string {
  if (!parameters?.length) {
    return apiPath;
  }
  
  let processedPath = apiPath;
  
  for (const param of parameters) {
    if (param.name && param.value !== undefined) {
      const placeholder = `{${param.name}}`;
      if (processedPath.includes(placeholder)) {
        processedPath = processedPath.replace(placeholder, encodeURIComponent(param.value));
      }
    }
  }
  
  return processedPath;
}

async function callApi(method: string, path: string, params: any, headers?: Record<string, string>): Promise<any> {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  const fullPath = `${API_BASE_PATH}${normalizedPath}`;
  
  const transformedParams = ['POST', 'PUT', 'PATCH', 'DELETE'].includes(method.toUpperCase()) 
    ? transformParameters(params) 
    : params;
  
  const apiClient = new ApiClient(`https://${API_HOST}`);
  
  console.log(`${method} ${fullPath}`);
  
  switch (method.toUpperCase()) {
    case 'GET':
      return apiClient.get(fullPath, headers);
    case 'POST':
      return apiClient.post(fullPath, transformedParams, headers);
    case 'PUT':
      return apiClient.put(fullPath, transformedParams, headers);
    case 'PATCH':
      return apiClient.put(fullPath, transformedParams, headers);
    case 'DELETE':
      return apiClient.delete(fullPath, headers);
    default:
      throw new Error(`Unsupported method: ${method}`);
  }
}

function formatBedrockResponse(
  messageVersion: string,
  actionGroup: string,
  apiPath: string,
  httpMethod: string,
  statusCode: number,
  responseData: any,
  errorMessage?: string
): OpenApiResponse {
  const responseBody = {
    'application/json': {
      body: responseData ? JSON.stringify(responseData) : '{}'
    }
  };

  return {
    messageVersion,
    response: {
      actionGroup,
      apiPath,
      httpMethod,
      httpStatusCode: statusCode,
      responseBody
    },
    ...(errorMessage ? { error: { message: errorMessage } } : {})
  };
}

async function extractToken(event: OpenApiEvent): Promise<string | null> {
  if (event.requestHeaders?.Authorization) {
    const authHeader = event.requestHeaders.Authorization;
    if (authHeader.startsWith('Bearer ')) {
      return authHeader.substring(7);
    }
  }

  if (event.sessionAttributes?.encryptedToken) {
    const [userId, tokenId, encryptedToken] = event.sessionAttributes.encryptedToken.split(':');
    return await decryptToken(encryptedToken, userId, tokenId);
  }
  
  if (event.promptSessionAttributes?.userId && event.promptSessionAttributes?.tokenId) {
    return await retrieveAndDecryptUserToken(
      event.promptSessionAttributes.userId, 
      event.promptSessionAttributes.tokenId
    );
  }

  return null;
}

export async function handler(event: OpenApiEvent): Promise<OpenApiResponse> {
  const { messageVersion, actionGroup, apiPath, httpMethod, parameters = [], requestBody } = event;

  console.log('Proxy handler invoked', { apiPath, httpMethod });

  try {
    const processedApiPath = processPathParameters(apiPath, parameters);
    const token = await extractToken(event);
    const headers: Record<string, string> = {};
    
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
      console.log('Authorization token added');
    }

    const response = await callApi(httpMethod, processedApiPath, requestBody, headers);
    console.log('API call successful');
    
    return formatBedrockResponse(messageVersion, actionGroup, apiPath, httpMethod, 200, response);
  } catch (error: any) {
    console.error('Proxy handler error', { error: error.message, statusCode: error.statusCode });
    return formatBedrockResponse(
      messageVersion,
      actionGroup,
      apiPath,
      httpMethod,
      error.statusCode || 500,
      null,
      error.message || 'An error occurred while processing the request'
    );
  }
}
