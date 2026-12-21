import type { components, paths } from './schema.gen';

export type Schemas = components['schemas'];
export type Schema<K extends keyof Schemas> = Schemas[K];
export type { components, paths };

type Method = 'get' | 'post' | 'put' | 'patch' | 'delete';

type Operation<P extends keyof paths, M extends Method> = paths[P] extends Record<M, infer O> ? O : never;

type JsonOf<R> = R extends { content: { 'application/json': infer B } } ? B : undefined;

type Success<O> = O extends { responses: infer R }
  ? JsonOf<R[Extract<keyof R, 200 | 201 | 202>]> | (204 extends keyof R ? undefined : never)
  : never;

export type ResponseOf<P extends keyof paths, M extends Method> = Success<Operation<P, M>>;

export type QueryOf<P extends keyof paths, M extends Method> =
  Operation<P, M> extends { parameters: { query?: infer Q } } ? Exclude<Q, undefined | never> : never;

export type BodyOf<P extends keyof paths, M extends Method> =
  Operation<P, M> extends { requestBody?: { content: { 'application/json': infer B } } } ? B : never;

export type MethodsOf<P extends keyof paths> = Extract<keyof paths[P], Method> extends infer K
  ? K extends Method
    ? paths[P][K] extends undefined | never
      ? never
      : K
    : never
  : never;

export type PathParams = Record<string, string | number>;
