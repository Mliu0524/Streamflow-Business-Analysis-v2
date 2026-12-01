import pandas as pd
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import StandardScaler
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    classification_report,
    confusion_matrix,
    accuracy_score,
    roc_auc_score
)

df = pd.read_csv('C:\\Users\\k65284v\\OneDrive - Newrez-Rithm\\Documents\\Maggie\'s Project\\StreamFlow\\Python Prep\\Training Dataset for Logistic Regression-processed.csv')
df.head()
df.info()
df['start_date'] = pd.to_datetime(df['start_date'])
df['end_date'] = pd.to_datetime(df['end_date'])
df['NextMonth'] = pd.to_datetime(df['NextMonth'])

df['NewCustomerFlag'] = (
    df['TenureMonths'] <= 3
).astype(int)

df['LowEngagementFlag'] = (
    df['MonthlyMins'] < 60
).astype(int)

df['NoViewingFlag'] = (
    df['MonthlyMins'] == 0
).astype(int)

df['NoViewingLastMonthFlag'] = (
    df['PrevMonthMins'] == 0
).astype(int)

df['HadNegativeTicketFlag'] = (
    df['Negative_ticket_count'] > 0
).astype(int)

df['ViewingDeclineFlag'] = (
    df['MoMViewingPctChange'] <= -0.20
).astype(int)

#drop new customer flag.
X = df.drop(columns=[
    'customer_id',
    'monthstart',
    'start_date',
    'end_date',
    'NextMonth',
    'ChurnFlag',
    'NewCustomerFlag',
    'MoMViewingPctChange',
    'PrevMonthMins',
    'Ticket_count',
    'Negative_ticket_count'
])

y = df['ChurnFlag']

# -------------------------------
# Train / Test Split
# -------------------------------

X_train, X_test, y_train, y_test = train_test_split(
    X,
    y,
    test_size=0.20,
    random_state=42,
    stratify=y
)

# -------------------------------
# Scale Features
# -------------------------------

scaler = StandardScaler()

X_train_scaled = scaler.fit_transform(X_train)
X_test_scaled = scaler.transform(X_test)

# -------------------------------
# Train Logistic Regression
# -------------------------------

model = LogisticRegression(
    max_iter=1000,
    random_state=42,
    class_weight='balanced'
)

model.fit(X_train_scaled, y_train)
# -------------------------------
# Predictions
# -------------------------------

y_pred = model.predict(X_test_scaled)

y_prob = model.predict_proba(X_test_scaled)[:,1]
# -------------------------------
# Evaluation
# -------------------------------

print("Accuracy:")
print(accuracy_score(y_test, y_pred))

print("\nConfusion Matrix:") #often the model is right
print(confusion_matrix(y_test, y_pred))

print("\nClassification Report:")
print(classification_report(y_test, y_pred))

print("\nROC AUC:")
print(roc_auc_score(y_test, y_prob))
print(df['ChurnFlag'].value_counts())

print(df[df['ChurnFlag'] == 1].head(20))


importance = pd.DataFrame({
    'Feature': X.columns,
    'Coefficient': model.coef_[0]
})

importance.sort_values(
    'Coefficient',
    ascending=False,
    inplace=True
)

print(importance)

