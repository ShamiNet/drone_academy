const express = require('express');
const cors = require('cors');
const bodyParser = require('body-parser');
const apiRoutes = require('./api_routes');

const app = express();

app.use(cors());
app.use(bodyParser.json());

// جميع مسارات الـ API (المقسمة في lib/routes/)
app.use('/api', apiRoutes);

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 Drone Academy API running on port ${PORT}`);
  console.log(`📡 Routes loaded from lib/routes/ via api_routes.js`);
});
