import { Request, Response } from 'express';
import { TodoRepository } from '../repositories/todoRepository';
import { NoteRepository } from '../repositories/noteRepository';
import { CreateTodoInput, UpdateTodoInput, TodoItem } from '../types';
import { createLogger, asyncHandler, ApiError } from '../middleware';

const logger = createLogger('TodoController');
const todoRepository = new TodoRepository();
const noteRepository = new NoteRepository();

const mapTodoItemToResponse = (item: TodoItem) => {
  return {
    id: item.todoId,
    title: item.title,
    description: item.description,
    completed: item.completed === true,
    createdAt: item.createdAt,
    updatedAt: item.updatedAt
  };
};

export const getAllTodos = asyncHandler(async (req: Request, res: Response) => {
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const todos = await todoRepository.getAllByUserId(req.user.userId);

  return res.status(200).json({
    items: todos.map(mapTodoItemToResponse)
  });
});

export const createTodo = asyncHandler(async (req: Request, res: Response) => {
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const { title, description, completed } = req.body as CreateTodoInput;

  if (!title) {
    throw new ApiError(400, 'Title is required');
  }

  if (title.length > 255) {
    throw new ApiError(400, 'Title must not exceed 255 characters');
  }

  if (description && description.length > 1024) {
    throw new ApiError(400, 'Description must not exceed 1024 characters');
  }

  const todoItem = await todoRepository.create(req.user.userId, { 
    title, 
    description,
    completed: completed === true
  });
  
  return res.status(201).json(mapTodoItemToResponse(todoItem));
});

export const getTodoById = asyncHandler(async (req: Request, res: Response) => {
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const todoItem = await todoRepository.getById(req.user.userId, req.params.id);

  if (!todoItem) {
    throw new ApiError(404, 'Todo not found');
  }
  
  return res.status(200).json(mapTodoItemToResponse(todoItem));
});

export const updateTodo = asyncHandler(async (req: Request, res: Response) => {
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const { userId } = req.user;
  const { id: todoId } = req.params;
  
  const existingTodo = await todoRepository.getById(userId, todoId);

  if (!existingTodo) {
    throw new ApiError(404, 'Todo not found');
  }

  const updates = { ...req.body } as UpdateTodoInput;
  
  if (updates.title && updates.title.length > 255) {
    throw new ApiError(400, 'Title must not exceed 255 characters');
  }

  if (updates.description && updates.description.length > 1024) {
    throw new ApiError(400, 'Description must not exceed 1024 characters');
  }

  if (Object.keys(updates).length === 0) {
    throw new ApiError(400, 'No updates provided');
  }

  if (updates.completed !== undefined) {
    updates.completed = updates.completed === true;
  }

  const updatedTodo = await todoRepository.updateById(userId, todoId, updates);
  
  return res.status(200).json(mapTodoItemToResponse(updatedTodo));
});

export const deleteTodo = asyncHandler(async (req: Request, res: Response) => {
  if (!req.user) {
    throw new ApiError(401, 'User not authenticated');
  }

  const { userId } = req.user;
  const { id: todoId } = req.params;
  
  const existingTodo = await todoRepository.getById(userId, todoId);

  if (!existingTodo) {
    throw new ApiError(404, 'Todo not found');
  }

  await noteRepository.deleteAllByTodoId(userId, todoId);
  await todoRepository.deleteById(userId, todoId);
  return res.status(204).send();
});
