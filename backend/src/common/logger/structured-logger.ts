import { LoggerService } from '@nestjs/common';
/** Structured JSON logger: one JSON object per line (no secrets — never log tokens/passwords). */
export class StructuredLogger implements LoggerService {
  private write(level: string, message: unknown, context?: string) {
    const entry = { ts: new Date().toISOString(), level, context: context || 'app', msg: typeof message === 'string' ? message : JSON.stringify(message) };
    // eslint-disable-next-line no-console
    console.log(JSON.stringify(entry));
  }
  log(message: unknown, context?: string) { this.write('info', message, context); }
  error(message: unknown, ...optionalParams: unknown[]) { this.write('error', message, optionalParams[0] as string); }
  warn(message: unknown, context?: string) { this.write('warn', message, context); }
  debug(message: unknown, context?: string) { this.write('debug', message, context); }
  verbose(message: unknown, context?: string) { this.write('verbose', message, context); }
}
