import { Request, Response } from 'express';
import { createLogger, asyncHandler, ApiError } from '../middleware';
import { BedrockAgentRuntimeClient, InvokeAgentCommand } from "@aws-sdk/client-bedrock-agent-runtime";
import { encryptAndStoreToken, deleteToken } from '../libs/encryption';

const logger = createLogger('ChatController');

const bedrockClient = new BedrockAgentRuntimeClient({ 
  region: process.env.AWS_REGION || 'eu-central-1'
});

export const handleChatMessage = asyncHandler(async (req: Request, res: Response) => {
  const AGENT_ID = process.env.BEDROCK_AGENT_ID;
  const AGENT_ALIAS_ID = process.env.BEDROCK_AGENT_ALIAS_ID;
  
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const userId = req.user.userId;
  const authToken = req.headers.authorization?.replace('Bearer ', '') || '';
  const { message, sessionId: clientSessionId, sessionAttributes = {} } = req.body;
  
  if (!message) {
    throw new ApiError(400, 'Message is required');
  }

  if (!AGENT_ID || !AGENT_ALIAS_ID) {
    logger.error('Bedrock Agent not configured', { AGENT_ID, AGENT_ALIAS_ID });
    throw new ApiError(500, 'Bedrock Agent not configured');
  }

  let tokenId = '';

  try {
    const sessionId = clientSessionId || `session-${userId}-${Date.now()}`;
    const sanitizedSessionId = sanitizeId(sessionId);
    
    if (authToken) {
      tokenId = await encryptAndStoreToken(userId, authToken);
      logger.debug('Token encrypted', { userId, tokenId });
    }
    
    const input = {
      agentId: AGENT_ID,
      agentAliasId: AGENT_ALIAS_ID,
      sessionId: sanitizedSessionId,
      inputText: message,
      sessionState: {
        sessionAttributes,
        promptSessionAttributes: {
          userId,
          tokenId
        }
      },
      enableTrace: true,
      enableMemory: true,
      endSession: false,
    };

    logger.info('Invoking Bedrock Agent', { sessionId: sanitizedSessionId });

    const command = new InvokeAgentCommand(input);
    let completion = "";
    const response = await bedrockClient.send(command);
    
    if (response.completion) {
      for await (const chunkEvent of response.completion) {
        if (chunkEvent.chunk?.bytes) {
          completion += new TextDecoder("utf-8").decode(chunkEvent.chunk.bytes);
        }
      }
    }

    if (tokenId) {
      await deleteToken(userId, tokenId);
      logger.debug('Token deleted', { userId, tokenId });
    }

    logger.info('Bedrock Agent response complete', { sessionId: sanitizedSessionId });

    return res.status(200).json({
      message: completion,
      timestamp: new Date().toISOString(),
      sessionId: sanitizedSessionId,
      sessionAttributes: {}
    });
  } catch (error: unknown) {
    const err = error as { name?: string; message?: string };
    
    logger.error('Bedrock Agent error', { errorType: err.name, message: err.message, userId });
    
    if (tokenId) {
      await deleteToken(userId, tokenId).catch(() => {});
    }
    
    if (err.name === 'ValidationException') {
      throw new ApiError(400, `Bedrock Agent validation error: ${err.message}`);
    } else if (err.name === 'AccessDeniedException') {
      throw new ApiError(403, 'Access denied to Bedrock Agent');
    } else if (err.name === 'ResourceNotFoundException') {
      throw new ApiError(404, 'Bedrock Agent or alias not found');
    } else if (err.name === 'ThrottlingException') {
      throw new ApiError(429, 'Too many requests to Bedrock Agent');
    } else {
      throw new ApiError(500, `Error communicating with Bedrock Agent: ${err.message}`);
    }
  }
});

function sanitizeId(id: string): string {
  if (typeof id !== 'string' || id.length === 0 || id.length > 1024) {
    throw new ApiError(400, 'Invalid session ID');
  }
  
  return id
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}
