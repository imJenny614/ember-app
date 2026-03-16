import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import recordingsRouter from './routes/recordings';
import cardsRouter from './routes/cards';

dotenv.config();

const app = express();
const port = parseInt(process.env.PORT ?? '3000', 10);

app.use(cors());
app.use(express.json());

app.get('/health', (_req, res) => {
  res.json({ status: 'ok', service: 'ember-backend' });
});

app.use('/api/v1/recordings', recordingsRouter);
app.use('/api/v1/cards', cardsRouter);

app.listen(port, () => {
  console.log(`Ember backend running on port ${port}`);
});

export default app;
