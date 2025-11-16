import { Request, Response, NextFunction } from 'express';
import { logger } from './logging';

export class ApiError extends Error {
  statusCode: number;
  isOperational: boolean;

  constructor(statusCode: number, message: string, isOperational = true) {
    super(message);
    this.statusCode = statusCode;
    this.isOperational = isOperational;
    Error.captureStackTrace(this, this.constructor);
  }
}

export const notFoundHandler = (req: Request, res: Response, next: NextFunction) => {
  const error = new ApiError(404, `Resource not found: ${req.originalUrl}`);
  next(error);
};

export const errorHandler = (err: Error | ApiError, req: Request, res: Response, next: NextFunction) => {
  const errorLogger = req.id ? logger.child({ requestId: req.id }) : logger;

  let statusCode = 500;
  let message = 'Internal Server Error';
  let stack: string | undefined = undefined;

  if (err instanceof ApiError) {
    statusCode = err.statusCode;
    message = err.message;
    
    if (!err.isOperational) {
      stack = err.stack;
    }
  }

  if (statusCode >= 500) {
    errorLogger.error(`Unhandled error: ${err.message}, Status: ${statusCode}, Path: ${req.path}, Method: ${req.method}, Stack: ${err.stack}`);
  } else {
    errorLogger.warn(`Client error: ${err.message}, Status: ${statusCode}, Path: ${req.path}, Method: ${req.method}`);
  }

  if (process.env.NODE_ENV === 'development' && err.stack) {
    stack = err.stack;
  }

  const errorResponse: Record<string, any> = {
    status: 'error',
    statusCode,
    message
  };

  if (stack && process.env.NODE_ENV === 'development') {
    errorResponse.stack = stack;
  }

  res.status(statusCode).json(errorResponse);
};

export const asyncHandler = (fn: (req: Request, res: Response, next: NextFunction) => Promise<any>) => {
  return (req: Request, res: Response, next: NextFunction) => {
    Promise.resolve(fn(req, res, next)).catch(next);
  };
};
