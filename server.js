const express = require('express');
const cors = require('cors');
const bodyParser = require('body-parser');
const apiRoutes = require('./api_routes');

const app = express();

app.use(cors());
app.use(bodyParser.json());

// ربط جميع المسارات ببادئة /api تلقائياً
app.use('/api', apiRoutes);

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  console.log(`🚀 DRONE ACADEMY SERVER IS LIVE`);
  console.log(`📡 Port: ${PORT}`);
  console.log(`🔗 Routes: Attached to /api`);
  console.log('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
});
