import { Request, Response, NextFunction } from 'express';
import { createLogger } from './logging';
import { ApiError } from './errorHandler';

const logger = createLogger('AuthMiddleware');

declare global {
  namespace Express {
    interface Request {
      user?: {
        userId: string;
        email?: string;
        username?: string;
      };
    }
  }
}

export const authMiddleware = (req: Request, res: Response, next: NextFunction) => {
  const authHeader = req.headers.authorization;
  
  if (!authHeader) {
    logger.warn('No authorization header');
    return next(new ApiError(401, 'No authorization header'));
  }

  const token = authHeader.replace('Bearer ', '');
  const parts = token.split('.');
  
  if (parts.length !== 3) {
    logger.warn('Invalid token format');
    return next(new ApiError(401, 'Invalid token format'));
  }

  try {
    const payload = JSON.parse(Buffer.from(parts[1], 'base64').toString());
    
    req.user = {
      userId: payload.sub,
      email: payload.email,
      username: payload['cognito:username']
    };

    logger.debug('User authenticated', { userId: payload.sub });
    next();
  } catch (error) {
    logger.error('Token parsing failed', { error: (error as Error).message });
    next(new ApiError(401, 'Invalid token payload'));
  }
};
