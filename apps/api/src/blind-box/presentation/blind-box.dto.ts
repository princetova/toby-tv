import { IsIn } from 'class-validator';

import { blindBoxMoods, type BlindBoxMood } from '../domain/blind-box.models.js';

export class BlindBoxPickDto {
  @IsIn(blindBoxMoods)
  mood!: BlindBoxMood;
}
