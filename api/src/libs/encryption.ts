import { 
  KMSClient, 
  EncryptCommand, 
  DecryptCommand,
  DescribeKeyCommand 
} from '@aws-sdk/client-kms';
import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient, PutCommand, GetCommand, DeleteCommand } from '@aws-sdk/lib-dynamodb';
import { v4 as uuidv4 } from 'uuid';
import { createLogger } from '../middleware';

const logger = createLogger('TokenEncryption');

// Initialize clients
const kmsClient = new KMSClient({});
const ddbClient = new DynamoDBClient({});
const ddbDocClient = DynamoDBDocumentClient.from(ddbClient);

// Get the KMS key ID from environment variables
const keyId = process.env.KMS_KEY_ID;
const tableName = process.env.TABLE_NAME || 'smart-todo-list-table';

export async function encryptAndStoreToken(userId: string, token: string): Promise<string> {
  if (!keyId) {
    logger.error('KMS key not configured');
    throw new Error('KMS key not configured');
  }
  
  const tokenId = uuidv4();
  
  const encryptionContext = {
    userId,
    tokenId,
    purpose: 'bedrock-agent-auth'
  };
  
  try {
    const encryptResult = await kmsClient.send(new EncryptCommand({
      KeyId: keyId,
      Plaintext: Buffer.from(token),
      EncryptionContext: encryptionContext
    }));
    
    if (!encryptResult.CiphertextBlob) {
      throw new Error('KMS encryption returned no ciphertext');
    }
    
    const expirationTime = new Date();
    expirationTime.setMinutes(expirationTime.getMinutes() + 2);
    const expiresAt = Math.floor(expirationTime.getTime() / 1000);
    
    await ddbDocClient.send(new PutCommand({
      TableName: tableName,
      Item: {
        PK: `user#${userId}#token`,
        SK: `token#${tokenId}`,
        encryptedToken: Buffer.from(encryptResult.CiphertextBlob).toString('base64'),
        encryptionContext,
        createdAt: new Date().toISOString(),
        expiresAt
      }
    }));
    
    logger.debug('Token encrypted and stored', { userId, tokenId });
    return tokenId;
  } catch (error) {
    logger.error('Failed to encrypt token', { userId, error: (error as Error).message });
    throw error;
  }
}

export async function deleteToken(userId: string, tokenId: string): Promise<void> {
  try {
    await ddbDocClient.send(new DeleteCommand({
      TableName: tableName,
      Key: {
        PK: `user#${userId}#token`,
        SK: `token#${tokenId}`
      }
    }));
    logger.debug('Token deleted', { userId, tokenId });
  } catch (error) {
    logger.error('Failed to delete token', { userId, tokenId, error: (error as Error).message });
    throw error;
  }
}

export async function retrieveAndDecryptToken(userId: string, tokenId: string): Promise<string> {
  if (!keyId) {
    logger.error('KMS key not configured');
    throw new Error('KMS key not configured');
  }
  
  try {
    const response = await ddbDocClient.send(new GetCommand({
      TableName: tableName,
      Key: {
        PK: `user#${userId}#token`,
        SK: `token#${tokenId}`
      }
    }));
    
    if (!response.Item?.encryptedToken) {
      logger.warn('Token not found', { userId, tokenId });
      throw new Error('Token not found');
    }
    
    const encryptedData = Buffer.from(response.Item.encryptedToken, 'base64');
    const encryptionContext = response.Item.encryptionContext || {
      userId,
      tokenId,
      purpose: 'bedrock-agent-auth'
    };
    
    const decryptResult = await kmsClient.send(new DecryptCommand({
      CiphertextBlob: encryptedData,
      EncryptionContext: encryptionContext,
      KeyId: keyId
    }));
    
    if (!decryptResult.Plaintext) {
      throw new Error('KMS decryption returned no plaintext');
    }
    
    logger.debug('Token retrieved and decrypted', { userId, tokenId });
    return Buffer.from(decryptResult.Plaintext).toString();
  } catch (error) {
    logger.error('Failed to decrypt token', { userId, tokenId, error: (error as Error).message });
    throw error;
  }
}
