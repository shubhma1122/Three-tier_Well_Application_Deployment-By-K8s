const express = require("express");
const axios = require("axios");
const bcrypt = require("bcrypt");
const cors = require("cors");

const app = express();
app.use(express.json());
app.use(cors());

const USER_SERVICE_URL = process.env.USER_SERVICE_URL || "http://localhost:4000";

app.post("/login", async (req, res) => {
  try {
    const { email, password } = req.body;
    if(!email || !password){
      return res.status(400).json({ message: "Missing email or password" });
    }

    const response = await axios.get(`${USER_SERVICE_URL}/get-user/${encodeURIComponent(email)}`);
    const user = response.data;

    if (!user) return res.status(404).json({ message: "User not found" });

    const passwordMatch = await bcrypt.compare(password, user.password);
    if (!passwordMatch) return res.status(401).json({ message: "Incorrect Password" });

    res.json({ message: "✅ Login Successful!" });
  } catch (err) {
    res.status(400).json({ message: "Login Error: " + (err.response?.data?.message || err.message) });
  }
});

// Signup goes through the backend, so the frontend never talks to the private subnet
app.post("/signup", async (req, res) => {
  try {
    const response = await axios.post(`${USER_SERVICE_URL}/signup`, req.body);
    res.status(response.status).json(response.data);
  } catch (err) {
    res.status(err.response?.status || 502).json(err.response?.data || { message: "User service unavailable" });
  }
});

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => console.log(`Auth Service on ${PORT}`));
