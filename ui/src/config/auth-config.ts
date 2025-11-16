/**
 * Centralized authentication configuration
 * 
 * This file contains all the authentication-related configuration for the application.
 * Configuration is loaded from:
 * 1. Runtime config (window.APP_CONFIG) - updated by deployment scripts
 * 2. Environment variables (VITE_*) - for local development
 * 3. Sensible defaults
 */

// TypeScript declaration for runtime config
declare global {
  interface Window {
    APP_CONFIG?: {
      cognito: {
        userPoolId: string;
        userPoolClientId: string;
        region: string;
      };
      api: {
        endpoint: string;
      };
    };
  }
}

// Type for runtime config
type RuntimeConfig = {
  cognito?: {
    userPoolId?: string;
    userPoolClientId?: string;
    region?: string;
  };
  api?: {
    endpoint?: string;
  };
};

// Get runtime config (loaded from /config.js)
const runtimeConfig: RuntimeConfig = window.APP_CONFIG || {};

// Cognito User Pool configuration
export const cognitoConfig = {
  userPoolId: 
    runtimeConfig.cognito?.userPoolId !== 'PLACEHOLDER_USER_POOL_ID' 
      ? runtimeConfig.cognito?.userPoolId 
      : import.meta.env.VITE_COGNITO_USER_POOL_ID,
  userPoolClientId: 
    runtimeConfig.cognito?.userPoolClientId !== 'PLACEHOLDER_USER_POOL_CLIENT_ID'
      ? runtimeConfig.cognito?.userPoolClientId
      : import.meta.env.VITE_COGNITO_USER_POOL_CLIENT_ID,
  region: 
    runtimeConfig.cognito?.region !== 'PLACEHOLDER_REGION'
      ? runtimeConfig.cognito?.region
      : import.meta.env.VITE_COGNITO_REGION || 'eu-central-1',
};

// API configuration
export const apiConfig = {
  endpoint: 
    runtimeConfig.api?.endpoint !== 'PLACEHOLDER_API_ENDPOINT'
      ? runtimeConfig.api?.endpoint
      : import.meta.env.VITE_API_ENDPOINT || '/api',
};
