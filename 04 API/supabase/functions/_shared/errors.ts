import type { components } from "./contract.gen.ts";

export type ErrorCode = components["schemas"]["ErrorCode"];
export type ErrorBody = components["schemas"]["Error"];

export const ERROR_STATUS: Record<ErrorCode, number> = {
  invalid_request: 400,
  unknown_pack: 404,
  unknown_version: 404,
  entitlement_required: 403,
  invalid_transaction: 422,
  week_out_of_range: 422,
  not_found: 404,
  method_not_allowed: 405,
  internal: 500,
};

export class ApiError extends Error {
  readonly code: ErrorCode;
  readonly status: number;

  constructor(code: ErrorCode, message: string, status?: number) {
    super(message);
    this.name = "ApiError";
    this.code = code;
    this.status = status ?? ERROR_STATUS[code];
  }
}

export function errorBody(code: ErrorCode, message: string): ErrorBody {
  return { error: { code, message } };
}
