import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';

function derive(password: string, salt: Buffer) {
  return new Promise<Buffer>((resolve, reject) => {
    scrypt(password, salt, 64, { N: 32768, r: 8, p: 3, maxmem: 64 * 1024 * 1024 }, (error, key) =>
      error ? reject(error) : resolve(key),
    );
  });
}

export async function hashPassword(password: string) {
  const salt = randomBytes(16);
  const key = await derive(password, salt);
  return ['scrypt-v1', salt.toString('hex'), key.toString('hex')].join('$');
}

export async function matches(password: string, encoded?: string) {
  const [scheme, salt, expected] = (encoded ?? '').split('$');
  const key = await derive(password, salt ? Buffer.from(salt, 'hex') : Buffer.alloc(16));
  return (
    scheme === 'scrypt-v1' &&
    expected?.length === 128 &&
    timingSafeEqual(key, Buffer.from(expected, 'hex'))
  );
}
