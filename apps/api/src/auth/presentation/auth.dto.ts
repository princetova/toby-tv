import { Transform } from 'class-transformer';
import {
  Equals,
  IsBoolean,
  IsOptional,
  IsString,
  MaxLength,
  MinLength,
} from 'class-validator';

const trim = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;

export class SyncProfileDto {
  @IsString()
  @Transform(trim)
  @MinLength(1)
  @MaxLength(80)
  displayName!: string;

  @Equals(true)
  acceptsTerms!: true;

  @IsOptional()
  @IsBoolean()
  marketingOptIn = false;
}

export class DeleteAccountDto {
  @Equals('DELETE')
  confirmation!: 'DELETE';
}
