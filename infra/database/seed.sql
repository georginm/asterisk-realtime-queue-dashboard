INSERT INTO ps_aors (
  id,
  max_contacts,
  remove_existing,
  qualify_frequency
) VALUES
  ('1001', 1, 'yes', 30),
  ('2001', 1, 'yes', 30)
ON DUPLICATE KEY UPDATE
  max_contacts = VALUES(max_contacts),
  remove_existing = VALUES(remove_existing),
  qualify_frequency = VALUES(qualify_frequency);

INSERT INTO ps_auths (
  id,
  auth_type,
  username,
  password
) VALUES
  ('1001', 'userpass', '1001', 'agent1001'),
  ('2001', 'userpass', '2001', 'caller2001')
ON DUPLICATE KEY UPDATE
  auth_type = VALUES(auth_type),
  username = VALUES(username),
  password = VALUES(password);

INSERT INTO ps_endpoints (
  id,
  transport,
  aors,
  auth,
  context,
  disallow,
  allow,
  direct_media,
  dtmf_mode,
  force_rport,
  rewrite_contact,
  rtp_symmetric,
  callerid
) VALUES
  (
    '1001', 'transport-udp', '1001', '1001', 'internal',
    'all', 'ulaw,alaw', 'no', 'rfc4733', 'yes', 'yes', 'yes',
    'Support Agent <1001>'
  ),
  (
    '2001', 'transport-udp', '2001', '2001', 'internal',
    'all', 'ulaw,alaw', 'no', 'rfc4733', 'yes', 'yes', 'yes',
    'Queue Caller <2001>'
  )
ON DUPLICATE KEY UPDATE
  transport = VALUES(transport),
  aors = VALUES(aors),
  auth = VALUES(auth),
  context = VALUES(context),
  disallow = VALUES(disallow),
  allow = VALUES(allow),
  direct_media = VALUES(direct_media),
  dtmf_mode = VALUES(dtmf_mode),
  force_rport = VALUES(force_rport),
  rewrite_contact = VALUES(rewrite_contact),
  rtp_symmetric = VALUES(rtp_symmetric),
  callerid = VALUES(callerid);

INSERT INTO queues (
  name,
  timeout,
  ringinuse,
  retry,
  wrapuptime,
  autofill,
  maxlen,
  servicelevel,
  strategy,
  joinempty,
  leavewhenempty,
  reportholdtime,
  timeoutrestart
) VALUES (
  'support',
  15,
  'no',
  3,
  5,
  'yes',
  0,
  60,
  'leastrecent',
  'yes',
  'no',
  'yes',
  'yes'
)
ON DUPLICATE KEY UPDATE
  timeout = VALUES(timeout),
  ringinuse = VALUES(ringinuse),
  retry = VALUES(retry),
  wrapuptime = VALUES(wrapuptime),
  autofill = VALUES(autofill),
  maxlen = VALUES(maxlen),
  servicelevel = VALUES(servicelevel),
  strategy = VALUES(strategy),
  joinempty = VALUES(joinempty),
  leavewhenempty = VALUES(leavewhenempty),
  reportholdtime = VALUES(reportholdtime),
  timeoutrestart = VALUES(timeoutrestart);
