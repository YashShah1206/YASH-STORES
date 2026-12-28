import { applyDecorators } from '@nestjs/common';
import { Transform } from 'class-transformer';
import { IsInt, IsString, Length, Matches, Max, Min, ValidateIf } from 'class-validator';

export const clean = (s: string) => s.normalize('NFKC').trim().replace(/\s+/gu, ' ');
export const Optional = () => ValidateIf((_object, value) => value !== undefined);
export const Text = (max: number, min = 1) =>
  applyDecorators(
    Transform(({ value }) => (typeof value === 'string' ? clean(value) : value)),
    IsString(),
    Length(min, max),
    Matches(/^[^\x00-\x1f\x7f]*$/),
  );
export const Whole = (min = 0) => applyDecorators(IsInt(), Min(min), Max(2147483647));
export const Username = () => applyDecorators(Text(40, 3), Matches(/^[a-zA-Z0-9_.-]+$/));
export const Password = () => applyDecorators(IsString(), Length(12, 128), Matches(/\S/));
export class Version {
  @Whole(1) version!: number;
}
